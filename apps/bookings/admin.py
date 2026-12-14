from django.contrib import admin
from .models import Passenger, Booking, Ticket

admin.site.register([Passenger, Booking, Ticket])
