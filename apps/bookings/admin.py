from django.contrib import admin

from .models import Passenger, Booking, Ticket


@admin.register(Passenger)
class PassengerAdmin(admin.ModelAdmin):
    list_display = ("first_name", "last_name", "passport_number")
    search_fields = ("first_name", "last_name", "passport_number")


class TicketInline(admin.TabularInline):
    model = Ticket
    extra = 0
    readonly_fields = ("ticket_number", "issued_at", "booking", "flight", "price_record", "price", "seat", "status")
    can_delete = False

    def has_add_permission(self, request, obj=None):
        return False


@admin.register(Booking)
class BookingAdmin(admin.ModelAdmin):
    list_display = ("booking_code", "passenger", "booking_date", "status")
    list_filter = ("status", "booking_date")
    search_fields = ("booking_code", "passenger__first_name", "passenger__last_name", "passenger__passport_number")
    date_hierarchy = "booking_date"
    readonly_fields = ("passenger", "booking_code", "booking_date", "status")
    inlines = (TicketInline,)

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Ticket)
class TicketAdmin(admin.ModelAdmin):
    list_display = ("ticket_number", "booking", "flight", "seat", "price", "status", "issued_at")
    list_filter = ("status", "issued_at", "flight")
    search_fields = ("ticket_number", "booking__booking_code", "flight__flight_number")
    readonly_fields = ("booking", "flight", "price_record", "price", "seat", "ticket_number", "issued_at", "status")

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False
