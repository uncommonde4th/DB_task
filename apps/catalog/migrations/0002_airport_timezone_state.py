from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("catalog", "0001_initial")]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[],
            state_operations=[
                migrations.AddField(
                    model_name="airport",
                    name="timezone_name",
                    field=models.CharField(default="UTC", max_length=64),
                ),
            ],
        ),
    ]
