from django.test import SimpleTestCase

from apps.bookings.forms import BookingLookupForm, PassengerBookingForm


class BookingFormTests(SimpleTestCase):
    def test_passenger_data_is_trimmed_and_normalized(self):
        form = PassengerBookingForm(data={
            "first_name": "  Ivan ",
            "last_name": " Petrov ",
            "passport_number": " ab123 ",
            "seat_id": 1,
            "price_id": 1,
        })
        self.assertTrue(form.is_valid())
        self.assertEqual(form.cleaned_data["first_name"], "Ivan")
        self.assertEqual(form.cleaned_data["last_name"], "Petrov")
        self.assertEqual(form.cleaned_data["passport_number"], "AB123")

    def test_booking_code_is_normalized(self):
        form = BookingLookupForm(data={"booking_code": " bk123456 "})
        self.assertTrue(form.is_valid())
        self.assertEqual(form.cleaned_data["booking_code"], "BK123456")

    def test_invalid_seat_id_is_rejected(self):
        form = PassengerBookingForm(data={
            "first_name": "Ivan",
            "last_name": "Petrov",
            "passport_number": "AB123",
            "seat_id": 0,
            "price_id": 1,
        })
        self.assertFalse(form.is_valid())
