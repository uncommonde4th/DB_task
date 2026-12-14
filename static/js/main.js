// Общие frontend-скрипты. Логику поиска выполняет Django на сервере.
document.addEventListener("DOMContentLoaded", () => {
  const departure = document.querySelector("#id_departure");
  const arrival = document.querySelector("#id_arrival");

  // Небольшая UX-подсказка; серверная форма всё равно повторно валидирует данные.
  if (departure && arrival) {
    departure.addEventListener("change", () => {
      if (departure.value && departure.value === arrival.value) {
        arrival.value = "";
      }
    });
  }
});
