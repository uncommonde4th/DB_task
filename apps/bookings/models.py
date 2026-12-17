from django.db import models
from apps.catalog.models import AircraftSeat
from apps.flights.models import Flight, FlightPrice


class Passenger(models.Model):
    passenger_id = models.BigAutoField(primary_key=True)
    first_name = models.CharField(max_length=50)
    last_name = models.CharField(max_length=50)
    passport_number = models.CharField(max_length=20, unique=True)

    class Meta:
        db_table = "passengers"

    def __str__(self):
        return f"{self.first_name} {self.last_name}"


class Booking(models.Model):
    CONFIRMED = "CONFIRMED"
    CANCELLED = "CANCELLED"
    STATUS_CHOICES = [(CONFIRMED, "Подтверждено"), (CANCELLED, "Отменено")]

    booking_id = models.BigAutoField(primary_key=True)
    passenger = models.ForeignKey(
        Passenger,
        on_delete=models.PROTECT,
        db_column="passenger_id",
        related_name="bookings",
    )
    booking_code = models.CharField(max_length=16, unique=True)
    booking_date = models.DateTimeField(auto_now_add=True)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default=CONFIRMED)

    class Meta:
        db_table = "bookings"
        ordering = ["-booking_date"]

    def __str__(self):
        return self.booking_code


class Ticket(models.Model):
    ISSUED = "ISSUED"
    CANCELLED = "CANCELLED"
    STATUS_CHOICES = [(ISSUED, "Выписан"), (CANCELLED, "Отменён")]

    ticket_id = models.BigAutoField(primary_key=True)
    booking = models.ForeignKey(
        Booking,
        on_delete=models.PROTECT,
        db_column="booking_id",
        related_name="tickets",
    )
    flight = models.ForeignKey(
        Flight, on_delete=models.PROTECT, db_column="flight_id", related_name="tickets"
    )
    price = models.DecimalField(max_digits=10, decimal_places=2)
    seat = models.ForeignKey(
        AircraftSeat, on_delete=models.PROTECT, db_column="seat_id"
    )
    ticket_number = models.CharField(max_length=20, unique=True)
    issued_at = models.DateTimeField(auto_now_add=True)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default=ISSUED)
    # price_id с составным FK (price_id, flight_id) обеспечивается SQL-уровнем.
    price_record = models.ForeignKey(
        FlightPrice,
        on_delete=models.PROTECT,
        db_column="price_id",
        related_name="tickets",
    )

    class Meta:
        db_table = "tickets"
        constraints = [
            models.UniqueConstraint(
                fields=["flight", "seat"],
                condition=models.Q(status="ISSUED"),
                name="tickets_one_issued_seat_per_flight",
            ),
            models.CheckConstraint(
                condition=models.Q(price__gt=0), name="ticket_price_positive"
            ),
        ]

    def __str__(self):
        return self.ticket_number
