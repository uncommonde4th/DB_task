from django.test import SimpleTestCase

from apps.flights.forms import FlightSearchForm


class FlightSearchFormTests(SimpleTestCase):
    def test_sort_options_are_validated(self):
        form = FlightSearchForm(data={"sort_by": "price_asc"})
        self.assertTrue(form.is_valid())
        self.assertEqual(form.cleaned_data["sort_by"], "price_asc")

    def test_unknown_sort_option_is_rejected(self):
        form = FlightSearchForm(data={"sort_by": "random"})
        self.assertFalse(form.is_valid())

    def test_invalid_date_is_rejected(self):
        form = FlightSearchForm(data={"departure_date": "not-a-date"})
        self.assertFalse(form.is_valid())
