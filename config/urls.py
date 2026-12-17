from django.contrib import admin
from django.urls import include, path

urlpatterns = [
    path("admin/", admin.site.urls),
    path("booking/", include("apps.bookings.urls")),
    path("analytics/", include("apps.analytics.urls")),
    path("", include("apps.flights.urls")),
]
