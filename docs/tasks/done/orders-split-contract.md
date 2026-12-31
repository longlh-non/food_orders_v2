---
executor: task-executor
scopes: [docs]
workKinds: [documentation, planning]
blockedBy: []
securityReview: required
---

# Orders split: contract for the payment-finished time (`paymentFinishedAt`)

Planned 2026-12-30. **Contract first, no code.** Skip this card and the next two (`orders-split-backend-payment-time`, `orders-split-shared-model`) if the owner answers open decision D1 with "use `placedAt`"; then `orders-split-restaurant-layout` sorts by `placedAt` only (see its card).

## Why

The restaurant screen's left column is sorted by "finishing payment time". No such field exists:

- `paymentDueAt` is cleared by every status change and is `null` for cash and static-QR orders.
- `placedAt` is the customer's phone clock and, for a transfer order, is the time the order was *placed*, not paid.
- `order_status_log` has the real server-clock time but no route reads it, and it is a 50,000-row ring buffer.

## Goal

Add one read-only field to every order reply: `paymentFinishedAt` (ISO-8601 UTC string or `null`), set by the **server clock**.

Proposed rules (owner to confirm, D2):

- **Every order, cash or transfer:** `null` while `awaiting_payment`. Set the first time the order leaves `awaiting_payment` to `preparing`, `paid` or `finished` (`confirm-payment`, or a staff `PATCH`). Never set at `POST /orders`.
- An expiry cancel and a staff cancel of an unpaid order leave it `null`. A cancel of an already-paid order keeps the value.
- A staff `PATCH` back to `awaiting_payment` clears it to `null`, so the order goes back to the right column.
- Orders stored before this change read back `null`; the apps fall back to `placedAt` for sorting.
- A transfer order switched to cash (`switch-to-cash`, `staff-switch-to-cash`) now becomes a cash order in `awaiting_payment` (see "Flow change" below), so the switch does **not** set the field; the later staff confirmation does.
- Never sent by a client: `POST /orders` with this field is 400 (unknown field, as for `paymentDueAt`).
- Carried by `GET /orders`, `GET /my-orders`, both streams and every order reply. Never changes any other rule, and is not in the CSV or the reports.

## Flow change: a cash order starts `awaiting_payment` (owner, 2026-12-30, D2 and D12)

Today a cash order starts `preparing`. New rule, so cash joins the "waiting for payment confirmation" column:

- `POST /orders`: `cash` now needs status `awaiting_payment` (was `preparing`). `bank_transfer_static` / `bank_transfer` are unchanged. A cash POST with `preparing` is 400 (method and status pair). Recommended: no compatibility window; a stale customer tab that still posts `preparing` gets 400 until reloaded (same deploy-order note as earlier status changes).
- Cash `paymentDueAt` stays `null`, so the expiry sweep never touches it. A cash order is never `paid` (unchanged: 409 "That status doesn't fit this payment method").
- Staff confirm the cash with the existing `PATCH /orders/{id}` to `preparing` (also `finished`, `cancelled`); no new route. That first move sets `paymentFinishedAt`.
- `switch-to-cash` (customer) and `staff-switch-to-cash` now end in `awaiting_payment` (was `preparing`), method `cash`, `paymentDueAt` null (owner answer, D13). The customer route's 409 for a cash order is unchanged.
- The kitchen no longer sees a cash order as in progress until staff confirm it: the restaurant badge, chime and cards follow the status, so a new cash order rings as `awaiting_payment` and sits in the right column.
- Excel reports count `finished` only: unchanged. Rate limits, unpaid static cap: unchanged (the static cap counts `bank_transfer_static` only).
- Deploy order: stop backend, dated backup, start new backend, **then** reload both apps (a stale customer tab fails at order time).

## Requirements

1. Edit `CLAUDE.md` ("Backend" API table rows, "Order rules" replies line, "Storage" schema step 14, "Order status log" untouched). **This needs the owner's explicit approval for this task** (`CLAUDE.md` is protected).
2. Add one line to `docs/decisions.md` for each owner answer (D1, D2, D12, D13). Update the "Order rules", "Payment by bank transfer" (the Cash bullet), "Notifications" and "Known limitations" text in `CLAUDE.md` wherever it says a cash order starts `preparing`.
3. Record the schema step 14 plan: `payment_finished_at TEXT` on `orders`, NULL for existing rows, no backfill, dated backup first. State that it cannot be undone without the backup.

## Non-goals

Any code, UI, a route that reads `order_status_log`, backfilling old orders from the log.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Every API row that returns an order mentions the field, and the rules above are written once | `security-reviewer` and `code-reviewer` read the diff (review) |
| Owner answers D1, D2, D12, D13 are in `docs/decisions.md` | review |
| No code, config or other file changed | `git diff --stat` (review) |
