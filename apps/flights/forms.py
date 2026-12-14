from django import forms
from apps.catalog.models import Airport


class FlightSearchForm(forms.Form):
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

    def clean(self):
        cleaned = super().clean()
        departure = cleaned.get("departure")
        arrival = cleaned.get("arrival")
        if departure and arrival and departure == arrival:
            raise forms.ValidationError("Аэропорты вылета и прилёта должны различаться.")
        return cleaned
