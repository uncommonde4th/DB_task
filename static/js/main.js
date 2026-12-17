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

// Выбор места для бронирования (через делегирование событий).
document.addEventListener("DOMContentLoaded", () => {
    const seatMap = document.querySelector("#seat-map");
    if (!seatMap) return;

    const seatIdInput = document.querySelector("#id_seat_id");
    const priceIdInput = document.querySelector("#id_price_id");
    const seatLabel = document.querySelector("#selected-seat-label");
    const bookingForm = document.querySelector("#booking-form");

    const resetSelectionUI = () => {
        seatMap.querySelectorAll("[data-seat]").forEach((item) => {
            item.classList.remove("selected");
            item.setAttribute("aria-pressed", "false");
        });
    };

    seatMap.addEventListener("click", (event) => {
        const seat = event.target.closest("button[data-seat]");
        if (!seat || seat.disabled) return;

        const seatId = seat.dataset.seatId || "";
        const priceId = seat.dataset.priceId || "";
        if (!seatId || !priceId) return;

        resetSelectionUI();
        seat.classList.add("selected");
        seat.setAttribute("aria-pressed", "true");

        if (seatIdInput) seatIdInput.value = seatId;
        if (priceIdInput) priceIdInput.value = priceId;

        if (seatLabel) {
            const number = seat.dataset.seat || "";
            const seatClass = seat.dataset.seatClass || "";
            const price = seat.dataset.price || "";
            seatLabel.textContent = `Выбрано место: ${number} · ${seatClass} · ${price} ₽`;
            seatLabel.classList.remove("is-error");
            seatLabel.classList.add("is-selected");
        }
    });

    if (bookingForm) {
        bookingForm.addEventListener("submit", (event) => {
            if (!seatIdInput?.value || !priceIdInput?.value) {
                event.preventDefault();
                if (seatLabel) {
                    seatLabel.textContent = "Сначала выберите свободное место на схеме.";
                    seatLabel.classList.remove("is-selected");
                    seatLabel.classList.add("is-error");
                }
                seatMap.scrollIntoView({ behavior: "smooth", block: "center" });
            }
        });
    }
});
