from django.shortcuts import render
from django.utils import timezone
from .forms import FlightSearchForm
from .models import Flight


def home(request):
    return render(request, "pages/home.html", {"form": FlightSearchForm()})


def search_flights(request):
    form = FlightSearchForm(request.GET or None)
    flights = Flight.objects.select_related(
        "departure_airport", "arrival_airport", "aircraft"
    ).prefetch_related("prices").filter(departure_time__gte=timezone.now()).order_by("departure_time")

    if form.is_valid():
        departure = form.cleaned_data.get("departure")
        arrival = form.cleaned_data.get("arrival")
        departure_date = form.cleaned_data.get("departure_date")
        if departure:
            flights = flights.filter(departure_airport=departure)
        if arrival:
            flights = flights.filter(arrival_airport=arrival)
        if departure_date:
            flights = flights.filter(departure_time__date=departure_date)

    return render(request, "pages/search_results.html", {
        "form": form,
        "flights": flights[:100],
    })
