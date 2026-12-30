---
executor: task-executor
scopes: [backend]
workKinds: [backend, quality-gate]
blockedBy: [orders-split-contract]
securityReview: required
---

# Backend: cash starts `awaiting_payment`; store and return `paymentFinishedAt`

Implements the rules of `orders-split-contract` (read it and the API table in `CLAUDE.md` first).

**Order of work (owner answers, 2026-12-30):** this card runs **before** `orders-cash-paid-and-switch-contract` and `orders-cash-paid-and-switch-backend`. Here "cash to `paid` is still 409" is correct (it is the current contract); the later backend card removes that 409, adds `staff-switch-to-static-transfer` and replaces this card's cash-to-`paid` test. Do not implement either of those here.

## Sources

`backend/lib/database.dart` (schema steps), `backend/lib/orders_api.dart` (create, PATCH, `confirm-payment`, both switch-to-cash routes, the expiry sweep, order JSON), `backend/test/orders_api_test.dart`, `backend/test/orders_payment_*_test.dart`.

## Goal

- Schema step 14: add `payment_finished_at TEXT` to `orders` (nullable, no backfill, never edit an older step).
- Write it in the same guarded `UPDATE ... WHERE` (or the same `INSERT`) as the status change, in the same transaction as the status-log row, using the injectable server clock. Do not add a second statement.
- Return `paymentFinishedAt` (string or `null`, always present) in every order JSON: `GET /orders`, `GET /my-orders`, both streams, POST/PATCH/payment-route replies. Never in the CSV or reports.
- `POST /orders` with `paymentFinishedAt` in the body stays 400 (unknown field).

- **Flow change** (see the contract card): `POST /orders` with `cash` needs `awaiting_payment` (`preparing` is 400); `switch-to-cash` and `staff-switch-to-cash` end in `awaiting_payment`; fix the status-log rows and any status check that assumed a new cash order is `preparing`.

## Non-goals

Any change to other statuses, payment rules, limits, the status log or the customer key. No backfill from `order_status_log`. Allowing cash `paid` and the new static-transfer switch route (`orders-cash-paid-and-switch-backend`).

## Tests written with the change

- cash POST with `awaiting_payment`: 200, field `null`; cash POST with `preparing`: 400; static POST: `null`.
- cash `PATCH` awaiting to `preparing`: field set once; cash to `paid`: still 409 (until the later card); both switch-to-cash routes give `cash` + `awaiting_payment` + `paymentDueAt` null + field `null`.
- expiry sweep never touches a cash order.
- unpaid static cap: both counters (database 30, per-address in-memory 5) count only `bank_transfer_static` orders in `awaiting_payment`; a cash order in `awaiting_payment` is never counted; a customer or staff switch to cash frees the place.
- `confirm-payment` on a static order (to `paid`): set; staff `PATCH` awaiting to `preparing`, `paid`, `finished`: set once; a later PATCH between paid states keeps the first value.
- `PATCH` back to `awaiting_payment`: cleared; expiry sweep and staff cancel of an unpaid order: stays `null`; cancel of a paid order: keeps it.
- a 200 no-op PATCH changes nothing.
- old rows (created before step 14, test migrates an in-memory DB from step 13) read back `null`.
- the field in every stream event; `customerKey` still absent.
- a POST carrying the field is 400.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above, schema step runs on an existing DB | `make backend-test`, `make backend-analyze` (gates) |
| Format | `make format-check` (gate) |
| Contract table and code agree, no unguarded write | `code-reviewer`, `security-reviewer` (review) |
| Migration on the owner's real database | owner, "unverified" until a dated backup and a real start |
