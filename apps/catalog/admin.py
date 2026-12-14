from django.contrib import admin
from .models import Airport, Aircraft, AircraftSeat, Gate

admin.site.register([Airport, Aircraft, AircraftSeat, Gate])
