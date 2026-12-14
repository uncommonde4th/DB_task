from django.urls import path
from . import views

app_name = "flights"

urlpatterns = [
    path("", views.home, name="home"),
    path("search/", views.search_flights, name="search"),
]
