
from django import forms


class PassengerBookingForm(forms.Form):
    first_name = forms.CharField(
        max_length=50,
        label="Имя",
        widget=forms.TextInput(attrs={
            "placeholder": "Введите имя",
            "autocomplete": "given-name",
        }),
    )

    last_name = forms.CharField(
        max_length=50,
        label="Фамилия",
        widget=forms.TextInput(attrs={
            "placeholder": "Введите фамилию",
            "autocomplete": "family-name",
        }),
    )

    passport_number = forms.CharField(
        max_length=20,
        label="Номер паспорта",
        strip=True,
        widget=forms.TextInput(attrs={
            "placeholder": "Введите номер паспорта",
            "autocomplete": "off",
        }),
    )

    seat_id = forms.IntegerField(
        min_value=1,
        widget=forms.HiddenInput(),
    )

    price_id = forms.IntegerField(
        min_value=1,
        widget=forms.HiddenInput(),
    )

    def clean_first_name(self):
        return self.cleaned_data["first_name"].strip()

    def clean_last_name(self):
        return self.cleaned_data["last_name"].strip()

    def clean_passport_number(self):
        return self.cleaned_data["passport_number"].strip().upper()
