from django.contrib import admin

from .models import Flight, FlightGate, FlightPrice


class FlightGateInline(admin.TabularInline):
    model = FlightGate
    extra = 0


class FlightPriceInline(admin.TabularInline):
    model = FlightPrice
    extra = 0


@admin.register(Flight)
class FlightAdmin(admin.ModelAdmin):
    list_display = (
        "flight_number", "departure_airport", "arrival_airport",
        "departure_time", "arrival_time", "aircraft",
    )
    list_filter = ("departure_airport", "arrival_airport", "departure_time")
    search_fields = (
        "flight_number", "departure_airport__iata_code", "arrival_airport__iata_code",
    )
    date_hierarchy = "departure_time"
    inlines = (FlightPriceInline, FlightGateInline)


@admin.register(FlightPrice)
class FlightPriceAdmin(admin.ModelAdmin):
    list_display = ("flight", "seat_class", "price", "valid_from", "valid_to")
    list_filter = ("seat_class", "valid_from", "valid_to")
    search_fields = ("flight__flight_number",)


@admin.register(FlightGate)
class FlightGateAdmin(admin.ModelAdmin):
    list_display = ("flight", "gate", "gate_type")
    list_filter = ("gate_type",)
    search_fields = ("flight__flight_number", "gate__gate_number")
