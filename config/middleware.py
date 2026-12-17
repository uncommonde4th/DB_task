from django.db import DatabaseError
from django.shortcuts import render


class DatabaseUnavailableMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        try:
            return self.get_response(request)
        except DatabaseError:
            return render(
                request,
                "pages/database_error.html",
                status=503,
            )
