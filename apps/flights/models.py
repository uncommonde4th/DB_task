from django.db import models
from apps.catalog.models import Aircraft, Airport, Gate


class Flight(models.Model):
    flight_id = models.BigAutoField(primary_key=True)
    flight_number = models.CharField(max_length=10)
    aircraft = models.ForeignKey(Aircraft, on_delete=models.PROTECT, db_column="aircraft_id", related_name="flights")
    departure_airport = models.ForeignKey(Airport, on_delete=models.PROTECT, db_column="departure_airport_id", related_name="departing_flights")
    arrival_airport = models.ForeignKey(Airport, on_delete=models.PROTECT, db_column="arrival_airport_id", related_name="arriving_flights")
    departure_time = models.DateTimeField()
    arrival_time = models.DateTimeField()

    class Meta:
        db_table = "flights"
        ordering = ["departure_time"]
        constraints = [
            models.UniqueConstraint(fields=["flight_number", "departure_time"], name="flight_number_departure_unique"),
            models.CheckConstraint(condition=~models.Q(departure_airport=models.F("arrival_airport")), name="flight_airports_different"),
            models.CheckConstraint(condition=models.Q(arrival_time__gt=models.F("departure_time")), name="flight_arrival_after_departure"),
        ]

    def __str__(self):
        return f"{self.flight_number}: {self.departure_airport} → {self.arrival_airport}"


class FlightGate(models.Model):
    DEPARTURE = "DEPARTURE"
    ARRIVAL = "ARRIVAL"
    flight_gate_id = models.BigAutoField(primary_key=True)
    flight = models.ForeignKey(Flight, on_delete=models.CASCADE, db_column="flight_id", related_name="flight_gates")
    gate = models.ForeignKey(Gate, on_delete=models.PROTECT, db_column="gate_id")
    gate_type = models.CharField(max_length=20, choices=[(DEPARTURE, "Вылет"), (ARRIVAL, "Прилёт")])

    class Meta:
        db_table = "flight_gates"
        constraints = [
            models.UniqueConstraint(fields=["flight", "gate_type"], name="flight_gate_type_unique"),
        ]


class FlightPrice(models.Model):
    ECONOMY = "ECONOMY"
    BUSINESS = "BUSINESS"
    FIRST = "FIRST"
    price_id = models.BigAutoField(primary_key=True)
    flight = models.ForeignKey(Flight, on_delete=models.CASCADE, db_column="flight_id", related_name="prices")
    seat_class = models.CharField(max_length=20, choices=[(ECONOMY, "Эконом"), (BUSINESS, "Бизнес"), (FIRST, "Первый")])
    price = models.DecimalField(max_digits=10, decimal_places=2)
    valid_from = models.DateField()
    valid_to = models.DateField()

    class Meta:
        db_table = "flight_prices"
        constraints = [
            models.CheckConstraint(condition=models.Q(price__gt=0), name="flight_price_positive"),
            models.CheckConstraint(condition=models.Q(valid_to__gte=models.F("valid_from")), name="flight_price_dates_valid"),
        ]
