from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("catalog", "0002_airport_timezone_state"),
        ("bookings", "0001_initial"),
    ]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[],
            state_operations=[
                migrations.AddField(
                    model_name="booking",
                    name="status",
                    field=models.CharField(
                        choices=[
                            ("CONFIRMED", "Подтверждено"),
                            ("CANCELLED", "Отменено"),
                        ],
                        default="CONFIRMED",
                        max_length=20,
                    ),
                ),
                migrations.AddField(
                    model_name="ticket",
                    name="status",
                    field=models.CharField(
                        choices=[("ISSUED", "Выписан"), ("CANCELLED", "Отменён")],
                        default="ISSUED",
                        max_length=20,
                    ),
                ),
                migrations.RemoveConstraint(
                    model_name="ticket",
                    name="ticket_flight_seat_unique",
                ),
                migrations.AddConstraint(
                    model_name="ticket",
                    constraint=models.UniqueConstraint(
                        condition=models.Q(status="ISSUED"),
                        fields=("flight", "seat"),
                        name="tickets_one_issued_seat_per_flight",
                    ),
                ),
            ],
        ),
    ]
