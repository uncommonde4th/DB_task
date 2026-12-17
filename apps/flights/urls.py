from django.urls import path
from . import views

app_name = "flights"

urlpatterns = [
    path("", views.home, name="home"),
    path("search/", views.search_flights, name="search"),
    path(
        "flight/<int:flight_id>/",
        views.flight_detail,
        name="detail",
    ),
]