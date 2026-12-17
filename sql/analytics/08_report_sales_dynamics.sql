WITH params AS (
    SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE AS local_today
),
calendar AS (
    SELECT generate_series(
        (p.local_today - 29)::TIMESTAMP,
        p.local_today::TIMESTAMP,
        INTERVAL '1 day'
    )::DATE AS sales_date
    FROM params AS p
),
daily_sales AS (
    SELECT
        (b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE AS sales_date,
        COUNT(DISTINCT b.booking_id)::BIGINT AS booking_count,
        COUNT(t.ticket_id)::BIGINT AS issued_ticket_count,
        SUM(t.price)::NUMERIC(14, 2) AS gross_revenue
    FROM public.bookings AS b
    JOIN public.tickets AS t ON t.booking_id = b.booking_id
    WHERE b.status = 'CONFIRMED'
      AND t.status = 'ISSUED'
      AND b.booking_date >= (
          ((CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE - 29)::TIMESTAMP
          AT TIME ZONE 'Europe/Moscow'
      )
      AND b.booking_date < (
          ((CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE + 1)::TIMESTAMP
          AT TIME ZONE 'Europe/Moscow'
      )
    GROUP BY (b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE
),
filled_days AS (
    SELECT
        c.sales_date,
        COALESCE(ds.booking_count, 0)::BIGINT AS booking_count,
        COALESCE(ds.issued_ticket_count, 0)::BIGINT AS issued_ticket_count,
        COALESCE(ds.gross_revenue, 0)::NUMERIC(14, 2) AS gross_revenue
    FROM calendar AS c
    LEFT JOIN daily_sales AS ds ON ds.sales_date = c.sales_date
),
window_metrics AS (
    SELECT
        *,
        LAG(gross_revenue) OVER (ORDER BY sales_date) AS previous_day_revenue,
        SUM(gross_revenue) OVER (
            ORDER BY sales_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::NUMERIC(14, 2) AS rolling_7_day_revenue,
        SUM(issued_ticket_count) OVER (
            ORDER BY sales_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::BIGINT AS rolling_7_day_tickets
    FROM filled_days
)
SELECT
    sales_date,
    booking_count,
    issued_ticket_count,
    gross_revenue,
    previous_day_revenue,
    CASE
        WHEN previous_day_revenue IS NULL OR previous_day_revenue = 0 THEN NULL
        ELSE ROUND(
            100.0 * (gross_revenue - previous_day_revenue)
            / previous_day_revenue,
            2
        )
    END AS revenue_change_percent,
    rolling_7_day_revenue,
    rolling_7_day_tickets
FROM window_metrics
ORDER BY sales_date;
