from django.contrib import admin
from django.urls import include, path

urlpatterns = [
    path("admin/", admin.site.urls),
    path("booking/", include("apps.bookings.urls")),
    path("", include("apps.flights.urls")),
]
