---
task: orders-split-backend-payment-time
status: passed
p0: 0
p1: 0
---

# Review: orders-split-backend-payment-time

Changed: `backend/lib/database.dart` (schema step 14), `backend/lib/orders_api.dart`, new `backend/test/payment_finished_at_test.dart`, two new cap tests in `backend/test/order_abuse_limits_test.dart`, and existing backend tests adapted to the new cash flow and schema version.

## Gates

| Command | Exit |
|---|---|
| `make backend-analyze` (reviewed candidate) | 0 |
| `make backend-test` (reviewed candidate, 1205 tests) | 0 |
| `make boundaries` (reviewed candidate) | 0 |
| `make format-check` (reviewed candidate) | 0 |
| `make check` (final candidate, same code as reviewed; 1284 app tests, 1205 backend tests) | 0 |

## Findings

Round 1 (code-reviewer): P0 0, P1 0, P2 2. No fix round was needed.

- P2-1: a switch to cash of a live order now writes a status-log row with `from` and `to` both `awaiting_payment`, while `CLAUDE.md` ("Order status log") speaks of "real status changes". **Deferred:** `orders-cash-paid-and-switch-contract` already plans that exact wording change (its "Status log" bullet, OD2).
- P2-2: `_finishedAtSql` relies on SQLite reading the old `status` inside the `UPDATE`. Documented in its comment and covered by the set, keep and clear tests. No change.

Security review: `security-orders-split-backend-payment-time.md`.

## Decisions made during the work

- **The switch routes keep writing one log row when the status doesn't change** (`awaiting_payment` to `awaiting_payment`). The payment method does change, and `CLAUDE.md` lists both switch routes under "What's recorded". It also matches OD2 of `orders-cash-paid-and-switch-contract`.
- **The set / keep / clear rule is one SQL `CASE` shared by `PATCH` and `confirm-payment`**, inside the existing guarded `UPDATE`, so there is one copy of the rule and no second statement.
- **The switch routes don't write `payment_finished_at`.** The orders they accept never have one.
- **The time is cut to whole milliseconds**, the same format as `paymentDueAt`.
- **The mock-order seed tool is unchanged:** mock orders read back `null`.

## Follow-ups

- Found while reading, not caused by this card: `GET /payment-info` leaves `staticQrImage` out when the static QR is not set up, while the API table says it is always present (`null`). Not fixed here.
- `docs/deploy.md` (update section) and `docs/runbook-local.md` (schema step list) don't mention step 14. Out of this card's `backend` scope.

## Unverified

- Step 14 on the owner's real database: needs a dated backup and a real start.
- Until `orders-cash-awaiting-payment-clients` is done, the customer app still posts cash as `preparing`, so **cash orders get 400 against this backend**. Don't deploy this backend alone.
