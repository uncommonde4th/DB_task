
from django.urls import path

from . import views

app_name = "bookings"

urlpatterns = [
    path("<int:flight_id>/", views.booking_page, name="create"),
]
