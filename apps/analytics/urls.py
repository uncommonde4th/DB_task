from django.urls import path

from . import views

app_name = "analytics"

urlpatterns = [
    path("", views.analytics_home, name="home"),
    path("report/<slug:report_slug>/", views.analytics_report, name="report"),
    path("refresh/", views.refresh_monthly_sales, name="refresh"),
]
