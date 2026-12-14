from django.contrib import admin
from .models import Flight, FlightGate, FlightPrice

admin.site.register([Flight, FlightGate, FlightPrice])
