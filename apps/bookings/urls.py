from django.urls import path

from . import views

app_name = "bookings"

urlpatterns = [
    path("manage/", views.manage_booking, name="manage"),
    path("<int:flight_id>/", views.booking_page, name="create"),
]
