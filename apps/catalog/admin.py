from django.contrib import admin

from .models import Airport, Aircraft, AircraftSeat, Gate


@admin.register(Airport)
class AirportAdmin(admin.ModelAdmin):
    list_display = ("iata_code", "name", "city", "timezone_name")
    search_fields = ("iata_code", "name", "city")
    ordering = ("city", "name")


@admin.register(Aircraft)
class AircraftAdmin(admin.ModelAdmin):
    list_display = ("model", "total_seats")
    search_fields = ("model",)


@admin.register(AircraftSeat)
class AircraftSeatAdmin(admin.ModelAdmin):
    list_display = ("seat_number", "aircraft", "seat_class")
    list_filter = ("seat_class", "aircraft")
    search_fields = ("seat_number", "aircraft__model")


@admin.register(Gate)
class GateAdmin(admin.ModelAdmin):
    list_display = ("gate_number", "airport")
    list_filter = ("airport",)
    search_fields = ("gate_number", "airport__iata_code", "airport__city")
