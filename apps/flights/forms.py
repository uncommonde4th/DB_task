
from django import forms

from apps.catalog.models import Airport


class FlightSearchForm(forms.Form):
    SEAT_CLASS_CHOICES = [
        ("", "Все классы"),
        ("ECONOMY", "Эконом"),
        ("BUSINESS", "Бизнес"),
        ("FIRST", "Первый"),
    ]

    SORT_CHOICES = [
        ("departure", "Сначала ближайшие вылеты"),
        ("price_asc", "Сначала дешёвые"),
        ("price_desc", "Сначала дорогие"),
        ("duration", "Сначала короткие рейсы"),
    ]

    departure = forms.ModelChoiceField(
        queryset=Airport.objects.order_by("city", "name"),
        required=False,
        label="Откуда",
        empty_label="Любой аэропорт",
    )

    arrival = forms.ModelChoiceField(
        queryset=Airport.objects.order_by("city", "name"),
        required=False,
        label="Куда",
        empty_label="Любой аэропорт",
    )

    departure_date = forms.DateField(
        required=False,
        label="Дата вылета",
        widget=forms.DateInput(attrs={"type": "date"}),
    )

    seat_class = forms.ChoiceField(
        choices=SEAT_CLASS_CHOICES,
        required=False,
        label="Класс обслуживания",
    )

    sort_by = forms.ChoiceField(
        choices=SORT_CHOICES,
        required=False,
        initial="departure",
        label="Сортировка",
    )

    def clean(self):
        cleaned = super().clean()

        departure = cleaned.get("departure")
        arrival = cleaned.get("arrival")

        if departure and arrival and departure == arrival:
            raise forms.ValidationError(
                "Аэропорты вылета и прилёта должны различаться."
            )

        return cleaned
