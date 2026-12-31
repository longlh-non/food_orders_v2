---
executor: task-executor
scopes: [customer, restaurant, shared]
workKinds: [flutter, quality-gate]
blockedBy: [orders-split-backend-payment-time]
---

# Apps: a cash order starts `awaiting_payment`

Follows the contract in `orders-split-contract` ("Flow change") and the backend card. Owner, 2026-12-30: cash orders start `awaiting_payment` and staff confirm the cash; recorded as D2, D12, D13.

Later the same day the owner changed the waiting card's buttons: `restaurant-confirm-payment-popup` (which runs after this card and the layout card) replaces the buttons below with "Đã nhận thanh toán" and "Hủy đơn này". The "Đã nhận tiền mặt" button here is therefore an **interim** one, so the app stays usable if the popup card is delayed.

## Sources

`lib/customer/` cart and order placing code, `lib/customer/state/my_orders.dart` (banner, labels, snackbars), `lib/shared/models/order.dart`, `lib/shared/api/order_api_client.dart`, `lib/restaurant/pages/orders_page.dart` (`_OrderCard` buttons, `_onRepoChanged`), `lib/restaurant/pages/order_status_dialogs.dart`, `lib/dev/demo.dart`, existing tests, the 10 ARB files.

## Goal

- Customer cart posts `cash` with status `awaiting_payment`. After ordering the customer sees a thank-you that says the shop will confirm payment (new string, all 10 ARBs); the banner shows the plain `awaiting_payment` label for a cash order and opens no payment page (already so for cash held in `awaiting_payment`).
- Restaurant card for a cash order in `awaiting_payment`: shows "Chưa thanh toán" with an **interim** main button "Đã nhận tiền mặt" (PATCH `preparing`, no `confirm-payment`, no transfer content line) plus the picker and cancel. No "Đã nhận chuyển khoản" for cash. `restaurant-confirm-payment-popup` later retires this button, the picker and the small cancel on waiting cards.
- `OrderStatus.localized` / payment text, chime and snackbar: a new cash order rings as `awaiting_payment` through the existing single path.
- Strings added to **all 10** `app_*.arb`; `vi` drafts need owner acceptance, the rest are unverified machine drafts.

## Non-goals

Backend changes, the two-column layout (next card), the final waiting-card buttons and popups (`restaurant-confirm-payment-popup`), any new route or dependency.

## Tests

Cart posts the pair; customer banner and thank-you for cash; restaurant cash card has the interim "Đã nhận tiền mặt" that sends PATCH `preparing` and no transfer buttons; chime rings once for a new cash order; ARB completeness test passes; existing tests updated, not weakened. (The popup card later rewrites the restaurant-card tests.)

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above | `make test`, `make analyze`, `make format-check`, `make boundaries` (gates) |
| Strings in all 10 ARBs | `test/shared/arb_completeness_test.dart` (gate) |
| Wording, real tablet and phone flow | owner acceptance, "unverified" until done |
