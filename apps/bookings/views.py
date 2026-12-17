
import json
import secrets

from django.db import DatabaseError, connection, transaction
from django.shortcuts import get_object_or_404, render
from django.utils import timezone

from apps.flights.models import Flight

from .forms import BookingLookupForm, PassengerBookingForm
from .models import Booking, Passenger


class SeatUnavailableError(Exception):
    """Выбранное место больше нельзя забронировать."""


def get_flight_seats(flight_id):
    """Получить все места самолёта, их занятость и действующие тарифы."""
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT
                s.seat_id,
                s.seat_number,
                s.seat_class,
                tariff.price_id,
                tariff.price,
                EXISTS (
                    SELECT 1
                    FROM public.tickets t
                    WHERE t.flight_id = f.flight_id
                      AND t.seat_id = s.seat_id
                      AND t.status = 'ISSUED'
                ) AS is_occupied
            FROM public.flights f
            JOIN public.aircraft_seats s
                ON s.aircraft_id = f.aircraft_id
            LEFT JOIN LATERAL (
                SELECT
                    fp.price_id,
                    fp.price
                FROM public.flight_prices fp
                WHERE fp.flight_id = f.flight_id
                  AND fp.seat_class = s.seat_class
                  AND fp.valid_from <= (
                      %s::timestamptz AT TIME ZONE 'Europe/Moscow'
                  )::date
                  AND (
                      fp.valid_to IS NULL
                      OR fp.valid_to >= (
                          %s::timestamptz AT TIME ZONE 'Europe/Moscow'
                      )::date
                  )
                ORDER BY fp.valid_from DESC, fp.price_id DESC
                LIMIT 1
            ) tariff ON TRUE
            WHERE f.flight_id = %s
            ORDER BY
                CASE s.seat_class
                    WHEN 'FIRST' THEN 1
                    WHEN 'BUSINESS' THEN 2
                    WHEN 'ECONOMY' THEN 3
                    ELSE 4
                END,
                substring(s.seat_number FROM '^[0-9]+')::integer,
                substring(s.seat_number FROM '[A-Z]+')
            """,
            [timezone.now(), timezone.now(), flight_id],
        )

        columns = [column[0] for column in cursor.description]
        seats = [
            dict(zip(columns, row))
            for row in cursor.fetchall()
        ]

    for seat in seats:
        seat["is_bookable"] = (
            not seat["is_occupied"]
            and seat["price_id"] is not None
        )

    return seats


def booking_page(request, flight_id):
    flight = get_object_or_404(
        Flight.objects.select_related(
            "departure_airport",
            "arrival_airport",
            "aircraft",
        ),
        flight_id=flight_id,
    )

    success = False
    booking_code = None
    ticket_number = None
    selected_seat = None
    selected_price = None

    if request.method == "POST":
        form = PassengerBookingForm(request.POST)

        if form.is_valid():
            seat_id = form.cleaned_data["seat_id"]
            price_id = form.cleaned_data["price_id"]

            try:
                with transaction.atomic():
                    with connection.cursor() as cursor:
                        cursor.execute(
                            """
                            SELECT
                                seat_id,
                                seat_number,
                                seat_class,
                                price_id,
                                price
                            FROM public.skyroute_get_available_seats(%s, %s)
                            """,
                            [flight_id, timezone.now()],
                        )

                        columns = [
                            column[0] for column in cursor.description
                        ]
                        available_seats = [
                            dict(zip(columns, row))
                            for row in cursor.fetchall()
                        ]

                    selected = next(
                        (
                            seat for seat in available_seats
                            if seat["seat_id"] == seat_id
                            and seat["price_id"] == price_id
                        ),
                        None,
                    )

                    if selected is None:
                        raise SeatUnavailableError

                    passenger, created = Passenger.objects.get_or_create(
                        passport_number=form.cleaned_data["passport_number"],
                        defaults={
                            "first_name": form.cleaned_data["first_name"],
                            "last_name": form.cleaned_data["last_name"],
                        },
                    )

                    booking_code = "BK" + secrets.token_hex(5).upper()
                    ticket_number = "TK" + secrets.token_hex(8).upper()

                    tickets_json = json.dumps([
                        {
                            "flight_id": flight.flight_id,
                            "price_id": selected["price_id"],
                            "seat_id": selected["seat_id"],
                            "ticket_number": ticket_number,
                        }
                    ])

                    with connection.cursor() as cursor:
                        cursor.execute(
                            """
                            SELECT created_booking_id, created_ticket_id
                            FROM public.skyroute_create_booking_with_tickets(
                                %s,
                                %s,
                                %s::jsonb
                            )
                            """,
                            [
                                passenger.passenger_id,
                                booking_code,
                                tickets_json,
                            ],
                        )
                        cursor.fetchone()

                success = True
                selected_seat = selected["seat_number"]
                selected_price = selected["price"]

            except SeatUnavailableError:
                form.add_error(
                    None,
                    "Это место уже недоступно или тариф изменился. "
                    "Обновите страницу и выберите другое место.",
                )

            except DatabaseError:
                form.add_error(
                    None,
                    "Не удалось оформить бронирование. "
                    "Возможно, место уже заняли. "
                    "Обновите страницу и попробуйте снова.",
                )

    else:
        form = PassengerBookingForm()

    all_seats = [] if success else get_flight_seats(flight_id)

    return render(
        request,
        "pages/booking.html",
        {
            "flight": flight,
            "form": form,
            "success": success,
            "all_seats": all_seats,
            "booking_code": booking_code,
            "ticket_number": ticket_number,
            "selected_seat": selected_seat,
            "selected_price": selected_price,
        },
    )


def manage_booking(request):
    booking = None
    form = BookingLookupForm(request.POST or request.GET or None)

    if request.method == "POST" and "cancel_booking" in request.POST:
        code = request.POST.get("booking_code", "").strip().upper()
        try:
            booking = Booking.objects.get(booking_code=code)
            with transaction.atomic():
                with connection.cursor() as cursor:
                    cursor.execute("CALL public.skyroute_cancel_booking(%s)", [booking.booking_id])
            booking.refresh_from_db()
            form = BookingLookupForm(initial={"booking_code": code})
        except Booking.DoesNotExist:
            form.add_error("booking_code", "Бронирование с таким кодом не найдено.")
        except DatabaseError:
            form.add_error(None, "Не удалось отменить бронирование. Попробуйте ещё раз.")

    elif form.is_valid():
        booking = (
            Booking.objects.select_related("passenger")
            .prefetch_related(
                "tickets__flight__departure_airport",
                "tickets__flight__arrival_airport",
                "tickets__seat",
            )
            .filter(booking_code=form.cleaned_data["booking_code"])
            .first()
        )
        if booking is None:
            form.add_error("booking_code", "Бронирование с таким кодом не найдено.")

    return render(
        request,
        "pages/bookings/manage.html",
        {"form": form, "booking": booking},
    )
