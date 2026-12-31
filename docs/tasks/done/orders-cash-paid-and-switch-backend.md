---
executor: task-executor
scopes: [backend, shared]
workKinds: [backend, flutter, quality-gate]
blockedBy: [orders-cash-paid-and-switch-contract]
securityReview: required
---

# Backend and client: cash may be `paid`; staff switch cash -> static transfer

Implements `orders-cash-paid-and-switch-contract` (read it and the API table in `CLAUDE.md` first). Invariant 3: the contract table is already changed; this task changes the backend, then `OrderApiClient` (and the repository wrapper), in the same task. No screen changes here.

It runs after `orders-split-backend-payment-time` (same functions in `backend/lib/orders_api.dart`: the PATCH write, both switch routes, `paymentFinishedAt`). Do not start before that card is archived; this card changes one of its tests (cash to `paid`).

## Sources

`backend/lib/orders_api.dart` (PATCH route and its "doesn't fit" check, `_switchRoute` / `_switchToCash`, `_isLiveAwaiting`, `confirm-payment` as the model for a guarded staff write, `_statusLog.record`, `_publish`, the static-QR check used by `POST /orders` and `GET /payment-info`), `backend/lib/order_limits.dart` (unpaid static cap, read-only here), `backend/lib/order_status_log.dart`, `backend/lib/database.dart` (check there is **no** `CHECK` on `order_status_log.via`; if there is one, stop and ask: a schema step would be needed), `lib/shared/api/order_api_client.dart` (`staffSwitchToCash`), `lib/shared/api/order_repository.dart`, backend and app tests that fake `OrderApiClient`.

## Goal

### 1. Cash may be `paid`

- Delete the `status == paid && !isAnyTransfer` check and its 409 text from the PATCH route. The cancelled-final check already runs before and stays. Cash may now go to `paid` from any non-cancelled status; every other PATCH rule is unchanged (the old `bank_transfer` still can't go to `awaiting_payment`).
- `paymentFinishedAt` follows the existing rules with no special case: first leave of `awaiting_payment` sets it; a later move between `preparing`, `paid`, `finished` keeps it; back to `awaiting_payment` clears it. Prove the cash cases by test.

### 2. `POST /orders/{id}/staff-switch-to-static-transfer`

- Route registered next to `staff-switch-to-cash`. **Staff gate first** (`_gate.checkRequest`, before any lookup, same session-or-password rule and 429 rule as the other staff routes), then `_expireIfOverdue` is not needed (cash has no deadline), then lookup (404 "Order not found"), then state (409 with the shared `_conflict()` text), then the static QR check (503 "Static QR transfer is not set up", the exact existing text and the same check that `POST /orders` uses, so one source of truth), then one guarded write.
- State: method `cash`, status `awaiting_payment`, `payment_due_at IS NULL`. Anything else is 409.
- Write, in `_atomically` with the log row, one statement: `UPDATE orders SET payment_method = 'bank_transfer_static' WHERE id = ? AND status = 'awaiting_payment' AND payment_method = 'cash' AND payment_due_at IS NULL`; no rows updated is 409. It sets no other column (status, `payment_due_at`, `payment_finished_at`, items, key hash unchanged).
- Status-log row in the same transaction: `via: 'staff-switch-to-static-transfer'`, `from` and `to` both `awaiting_payment`, `_staffActor(gated)`. A failed log insert is the existing fixed 500 (`_logFailed`).
- `_publish(id)` after the commit, as the other payment routes: the order reaches the staff stream and the matching customer stream, never with `customerKey`.
- **Unpaid static cap:** do **not** call the cap's refuse path and do **not** touch the per-address counter (contract rule C). The database count already includes the order afterwards (method + status). No change to `order_limits.dart` is expected; if one seems necessary, stop and record why.
- No new dependency, no new schema step, no new setting. Never put request data, a key or the staff password in a response, a log line or an error text.

### 3. Client

- `OrderApiClient.staffSwitchToStaticTransfer(String id, {required Map<String,String> staffHeaders})` modelled exactly on `staffSwitchToCash` (same error mapping: 401, 403, 404, 409, 429, 503 to the existing typed failures; add a distinct failure for 503 "static not set up" only if the existing mapping cannot tell it from other 503s, so the screen can show a fixed text). Return the updated `Order`.
- The matching `OrderRepository` method the restaurant screen calls (same shape as `switchToCash`; it must not invent local state, the stream delivers the update).
- Update every fake client in tests so the abstract surface still compiles.

## Non-goals

Any widget, string or ARB change, the `confirm-payment` route, a customer route for cash -> transfer, a schema step, changes to the cap, the CSV or the reports.

## Tests written with the change

Backend (`backend/test/`, in-memory database):

- PATCH cash to `paid` from `preparing`, `finished` and `awaiting_payment`: 200; `paymentFinishedAt` as the rules (set at the first leave from `awaiting_payment`; a `preparing` -> `paid` keeps it; a `paid` -> `finished` keeps it; back to `awaiting_payment` clears it). A cancelled cash order PATCHed to `paid`: 409 "A cancelled order can't be changed". PATCH `paid` to `paid` on cash: 200 no-op. The text "That status doesn't fit this payment method" appears nowhere in `backend/lib` (grep in the review, not a test).
- Replace the old "cash to `paid` is 409" test from the payment-time card with the 200 case; the old `bank_transfer` rules are unchanged.
- Switch route: 200 for a cash `awaiting_payment` order with the static QR set up: method `bank_transfer_static`, status `awaiting_payment`, `paymentDueAt` `null`, `paymentFinishedAt` `null`, items and amount equal, `customerKey` absent, a staff-stream event and a customer-stream event carry the new method.
- 409: cash `preparing`, `paid`, `finished`, `cancelled`; a static order; an old `bank_transfer` order; an expired order. Each leaves the row unchanged and writes no log row.
- 503 "Static QR transfer is not set up" when `STATIC_QR_IMAGE` is unset or the file is missing; row unchanged, no log row. Check order: a 409 state wins over a 503.
- 404 unknown id; 401 without a staff check, 403 with staff routes disabled, 429 with a locked password and the password headers, and a valid session is never 429; the check happens **before** the lookup (a 401 for an unknown id).
- Cap: with 30 static `awaiting_payment` orders in the database the switch still returns 200 (total goes to 31) and the next `POST /orders` static is 503 "Too many unpaid transfer orders"; the per-address counter of the client that placed the cash order is unchanged; with 5 static orders from one address, the switch still works; a switch back with `staff-switch-to-cash` frees the database place.
- Status log: exactly one row with the new `via`, both statuses `awaiting_payment`, the session id and device label, no customer name, item or key; a forced log failure gives the fixed 500 and the order keeps `cash`.
- Race: two concurrent switch requests, one 200 and one 409 (the guarded write).
- Existing round trips still pass: static -> `staff-switch-to-cash` -> `staff-switch-to-static-transfer` -> cash again; the customer `switch-to-cash` on the switched order is 200 (accepted risk, documented).

Client (`test/`): `staffSwitchToStaticTransfer` posts to the right path with the staff headers and no body, parses the order, maps 401, 404, 409, 429 and 503 to the typed failures; the repository wrapper calls it.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above | `make backend-test`, `make backend-analyze`, `make test`, `make analyze` (gates) |
| Format, boundaries | `make format-check`, `make boundaries` (gates) |
| Contract table and code agree; one guarded write per change; gate before lookup; no request data echoed | `code-reviewer`, `security-reviewer` (review) |
| Migration needed? None expected | `code-reviewer` |
| Real server behaviour with the new route behind the Caddy proxy | owner acceptance, "unverified" until done (the restaurant host forwards all of `/api/*`; the customer host allow-list does **not** include this route, which is correct) |

## Open owner decisions

See the contract card (OD1 to OD3). Defaults are implemented.
