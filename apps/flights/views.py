
from django.core.paginator import Paginator
from django.db.models import (
    DurationField,
    ExpressionWrapper,
    F,
    Min,
    Prefetch,
    Q,
)
from django.shortcuts import render
from django.utils import timezone
from django.shortcuts import get_object_or_404
from .forms import FlightSearchForm
from .models import Flight, FlightPrice


def home(request):
    return render(
        request,
        "pages/home.html",
        {"form": FlightSearchForm()},
    )


def search_flights(request):
    form = FlightSearchForm(request.GET or None)

    flights = (
        Flight.objects.select_related(
            "departure_airport",
            "arrival_airport",
            "aircraft",
        )
        .annotate(
            duration=ExpressionWrapper(
                F("arrival_time") - F("departure_time"),
                output_field=DurationField(),
            )
        )
        .filter(departure_time__gte=timezone.now())
    )

    seat_class = None

    sort_by = "departure"

    if form.is_valid():
        departure = form.cleaned_data.get("departure")
        arrival = form.cleaned_data.get("arrival")
        departure_date = form.cleaned_data.get("departure_date")
        seat_class = form.cleaned_data.get("seat_class")
        sort_by = form.cleaned_data.get("sort_by") or "departure"

        if departure:
            flights = flights.filter(
                departure_airport=departure
            )

        if arrival:
            flights = flights.filter(
                arrival_airport=arrival
            )

        if departure_date:
            flights = flights.filter(
                departure_time__date=departure_date
            )

        if seat_class:
            flights = flights.filter(
                prices__seat_class=seat_class
            ).distinct()

    price_filter = (
        Q(prices__seat_class=seat_class)
        if seat_class
        else Q()
    )

    flights = flights.annotate(
        cheapest_price=Min(
            "prices__price",
            filter=price_filter,
        )
    )

    if sort_by == "price_asc":
        flights = flights.order_by(
            F("cheapest_price").asc(nulls_last=True),
            "departure_time",
        )
    elif sort_by == "price_desc":
        flights = flights.order_by(
            F("cheapest_price").desc(nulls_last=True),
            "departure_time",
        )
    elif sort_by == "duration":
        flights = flights.order_by(
            "duration",
            "departure_time",
        )
    else:
        flights = flights.order_by("departure_time")

    price_queryset = FlightPrice.objects.order_by("price")

    if seat_class:
        price_queryset = price_queryset.filter(
            seat_class=seat_class
        )

    flights = flights.prefetch_related(
        Prefetch("prices", queryset=price_queryset)
    )

    total_count = flights.count()
    page_obj = Paginator(flights, 20).get_page(request.GET.get("page"))
    flights = list(page_obj.object_list)

    for flight in flights:
        total_seconds = int(flight.duration.total_seconds())
        hours = total_seconds // 3600
        minutes = (total_seconds % 3600) // 60

        flight.duration_label = f"{hours} ч {minutes:02d} мин"

    query_params = request.GET.copy()
    query_params.pop("page", None)

    return render(
        request,
        "pages/search_results.html",
        {
            "form": form,
            "flights": flights,
            "total_count": total_count,
            "page_obj": page_obj,
            "querystring": query_params.urlencode(),
        },
    )

def flight_detail(request, flight_id):
    flight = get_object_or_404(
        Flight.objects.select_related(
            "departure_airport",
            "arrival_airport",
            "aircraft",
        ).prefetch_related("prices"),
        flight_id=flight_id,
    )

    duration = flight.arrival_time - flight.departure_time
    total_minutes = int(duration.total_seconds() // 60)

    hours = total_minutes // 60
    minutes = total_minutes % 60

    return render(
        request,
        "pages/flight_detail.html",
        {
            "flight": flight,
            "duration_label": f"{hours} ч {minutes:02d} мин",
        },
    )