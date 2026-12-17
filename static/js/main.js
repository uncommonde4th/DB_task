// Общие frontend-скрипты. Логику поиска выполняет Django на сервере.
document.addEventListener("DOMContentLoaded", () => {
    const departure = document.querySelector("#id_departure");
    const arrival = document.querySelector("#id_arrival");

    if (departure && arrival) {
        departure.addEventListener("change", () => {
            if (departure.value && departure.value === arrival.value) {
                arrival.value = "";
            }
        });
    }
});

// Выбор места для бронирования.
document.addEventListener("DOMContentLoaded", () => {
    const seatMap = document.querySelector("#seat-map");

    if (!seatMap) return;

    const seatIdInput = document.querySelector("#id_seat_id");
    const priceIdInput = document.querySelector("#id_price_id");
    const seatLabel = document.querySelector("#selected-seat-label");
    const seats = seatMap.querySelectorAll("[data-seat]");

    seats.forEach((seat) => {
        seat.addEventListener("click", () => {
            seats.forEach((item) => {
                item.classList.remove("selected");
                item.setAttribute("aria-pressed", "false");
            });

            seat.classList.add("selected");
            seat.setAttribute("aria-pressed", "true");

            seatIdInput.value = seat.dataset.seatId;
            priceIdInput.value = seat.dataset.priceId;

            const number = seat.dataset.seat;
            const seatClass = seat.dataset.seatClass;
            const price = seat.dataset.price;

            seatLabel.textContent =
                `Выбрано место: ${number} · ${seatClass} · ${price} ₽`;
        });
    });

    const bookingForm = document.querySelector("#booking-form");

    if (bookingForm) {
        bookingForm.addEventListener("submit", (event) => {
            if (!seatIdInput.value || !priceIdInput.value) {
                event.preventDefault();
                seatLabel.textContent = "Сначала выберите место.";
            }
        });
    }
});
