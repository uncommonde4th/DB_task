from django.db import models


class Airport(models.Model):
    airport_id = models.BigAutoField(primary_key=True)
    iata_code = models.CharField(max_length=3, unique=True)
    name = models.CharField(max_length=100)
    city = models.CharField(max_length=100)
    timezone_name = models.CharField(max_length=64, default="UTC")

    class Meta:
        db_table = "airports"
        ordering = ["city", "name"]

    def __str__(self):
        return f"{self.iata_code} — {self.city}"


class Aircraft(models.Model):
    aircraft_id = models.BigAutoField(primary_key=True)
    model = models.CharField(max_length=100)
    total_seats = models.PositiveIntegerField()

    class Meta:
        db_table = "aircrafts"
        constraints = [
            models.CheckConstraint(
                condition=models.Q(total_seats__gt=0),
                name="aircraft_total_seats_positive",
            )
        ]

    def __str__(self):
        return self.model


class AircraftSeat(models.Model):
    ECONOMY = "ECONOMY"
    BUSINESS = "BUSINESS"
    FIRST = "FIRST"
    CLASS_CHOICES = [(ECONOMY, "Эконом"), (BUSINESS, "Бизнес"), (FIRST, "Первый")]

    seat_id = models.BigAutoField(primary_key=True)
    aircraft = models.ForeignKey(
        Aircraft,
        on_delete=models.PROTECT,
        db_column="aircraft_id",
        related_name="seats",
    )
    seat_number = models.CharField(max_length=5)
    seat_class = models.CharField(max_length=20, choices=CLASS_CHOICES)

    class Meta:
        db_table = "aircraft_seats"
        constraints = [
            models.UniqueConstraint(
                fields=["aircraft", "seat_number"], name="aircraft_seat_number_unique"
            ),
        ]

    def __str__(self):
        return f"{self.aircraft} / {self.seat_number}"


class Gate(models.Model):
    gate_id = models.BigAutoField(primary_key=True)
    airport = models.ForeignKey(
        Airport, on_delete=models.PROTECT, db_column="airport_id", related_name="gates"
    )
    gate_number = models.CharField(max_length=10)

    class Meta:
        db_table = "gates"
        constraints = [
            models.UniqueConstraint(
                fields=["airport", "gate_number"], name="airport_gate_number_unique"
            ),
        ]

    def __str__(self):
        return f"{self.airport.iata_code} · {self.gate_number}"
