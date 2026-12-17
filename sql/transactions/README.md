# SkyRoute concurrency demonstration

This demo reproduces two independent users trying to buy the same seat on the same flight.
The protection mechanism is the partial unique index `tickets_one_issued_seat_per_flight`.
The booking routine translates its unique violation into an explicit error naming that constraint.

## 1. Prepare persistent demo fixtures

Run from the project root:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U skyroute_app -d skyroute \
  < database/sql/transactions/001_prepare_concurrency_demo.sql
```

The setup commits only dedicated demo fixture rows. It first removes leftover demo bookings/tickets from a previous attempt.

## 2. Open two independent sessions

Open two terminal panes. In each one, connect independently:

```bash
docker compose exec db psql -U skyroute_app -d skyroute
```

### Session A

Run the statements in `002_concurrency_session_a.sql` one by one, or paste its contents.
When `SELECT pg_sleep(30)` starts, immediately go to Session B.
Session A should return from sleep and commit successfully.

### Session B

While Session A is sleeping, run the statements in `003_concurrency_session_b.sql`.
The booking call should wait for Session A's transaction. After A commits, B should fail with a unique-violation error for `tickets_one_issued_seat_per_flight`.
Then execute in Session B:

```sql
ROLLBACK;
```

A second sale must not succeed. The partial unique index is the final concurrency-safe arbiter even if two transactions both began when the seat appeared available.

## 3. Verify result

After both sessions finish, run:

```bash
docker compose exec -T db psql -U skyroute_app -d skyroute \
  < database/sql/transactions/004_verify_concurrency_result.sql
```

Expected: one `ISSUED` ticket for seat `99A`; booking `CC-BOOK-A` exists, and `CC-BOOK-B` does not.

## 4. Cleanup (optional)

After saving screenshots/output for the report, remove the demo bookings and tickets:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U skyroute_app -d skyroute \
  < database/sql/transactions/005_cleanup_concurrency_demo.sql
```

The audit rows are intentionally retained. Airport, aircraft, seat, flight and tariff fixtures are also retained so the demo can be repeated; they are isolated by the `CC901` flight number and `99A` seat number.
