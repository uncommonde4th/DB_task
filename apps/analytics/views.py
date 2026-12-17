from pathlib import Path

from django.contrib import messages
from django.core.paginator import Paginator
from django.db import DatabaseError, connection
from django.shortcuts import redirect, render
from django.views.decorators.http import require_POST

SQL_DIR = Path(__file__).resolve().parents[2] / "database" / "sql" / "analytics"
REPORTS = {
    "available-flights": ("01_available_flights.sql", "Доступность рейсов и мест"),
    "flight-sales": ("02_flight_sales.sql", "Продажи и загрузка рейсов"),
    "popular-routes": ("03_popular_routes.sql", "Популярные маршруты"),
    "passenger-sales": ("04_passenger_sales_summary.sql", "Продажи по пассажирам"),
    "seat-class-demand": ("05_seat_class_demand.sql", "Спрос по классам обслуживания"),
    "unsold-flights": ("06_upcoming_flights_without_sales.sql", "Рейсы без продаж"),
    "flight-performance": (
        "07_report_flight_performance.sql",
        "Комплексный отчёт по эффективности рейсов",
    ),
    "sales-dynamics": (
        "08_report_sales_dynamics.sql",
        "Комплексный отчёт по динамике продаж",
    ),
    "monthly-route-sales": (
        "09_monthly_route_sales.sql",
        "Месячные продажи по маршрутам и классам (материализованный отчёт)",
    ),
}


def _run_query(sql, params=None):
    with connection.cursor() as cursor:
        cursor.execute(sql, params or [])
        columns = [column[0] for column in cursor.description]
        return [dict(zip(columns, row)) for row in cursor.fetchall()]


def analytics_home(request):
    cards = [
        {"slug": slug, "title": title}
        for slug, (_, title) in REPORTS.items()
        if slug != "monthly-route-sales"
    ]
    with connection.cursor() as cursor:
        cursor.execute("""
            SELECT COUNT(*) FROM public.flights WHERE departure_time >= CURRENT_TIMESTAMP
            """)
        upcoming_flights = cursor.fetchone()[0]
        cursor.execute("""
            SELECT COUNT(*) FROM public.bookings WHERE status = 'CONFIRMED'
            """)
        confirmed_bookings = cursor.fetchone()[0]
        cursor.execute("""
            SELECT COALESCE(SUM(price), 0)
            FROM public.tickets
            WHERE status = 'ISSUED'
            """)
        issued_revenue = cursor.fetchone()[0]

    return render(
        request,
        "pages/analytics/home.html",
        {
            "reports": cards,
            "upcoming_flights": upcoming_flights,
            "confirmed_bookings": confirmed_bookings,
            "issued_revenue": issued_revenue,
        },
    )


def analytics_report(request, report_slug):
    report = REPORTS.get(report_slug)
    if report is None:
        return redirect("analytics:home")

    filename, title = report
    sql = (SQL_DIR / filename).read_text(encoding="utf-8").strip().rstrip(";")
    page_size = 25
    try:
        count_rows = _run_query(
            f"SELECT COUNT(*) AS total_count FROM ({sql}) AS report_rows"
        )
        total_count = count_rows[0]["total_count"]
        page_obj = Paginator(range(total_count), page_size).get_page(
            request.GET.get("page")
        )
        rows = _run_query(
            f"{sql} LIMIT %s OFFSET %s",
            [page_size, page_obj.start_index() - 1],
        )
    except DatabaseError:
        messages.error(
            request, "Не удалось выполнить отчёт. Проверьте состояние базы данных."
        )
        total_count = 0
        rows = []
        page_obj = Paginator([], page_size).get_page(1)

    page_obj.object_list = rows
    columns = list(rows[0].keys()) if rows else []
    return render(
        request,
        "pages/analytics/report.html",
        {
            "title": title,
            "report_slug": report_slug,
            "columns": columns,
            "page_obj": page_obj,
            "row_count": total_count,
        },
    )


@require_POST
def refresh_monthly_sales(request):
    try:
        with connection.cursor() as cursor:
            cursor.execute("CALL public.skyroute_refresh_monthly_route_sales()")
        messages.success(request, "Материализованное представление обновлено.")
    except DatabaseError:
        messages.error(request, "Не удалось обновить материализованное представление.")
    return redirect("analytics:home")