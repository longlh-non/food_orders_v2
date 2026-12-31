---
executor: task-executor
scopes: [customer, shared]
workKinds: [flutter, quality-gate]
blockedBy: [orders-cash-paid-and-switch-backend]
---

# Customer: the banner follows a staff switch cash -> static transfer, and a cash `paid` order

Follows `orders-cash-paid-and-switch-contract`. Expected to be **mostly tests**: the banner builds its tap target from each order's current method and status (`lib/customer/pages/menu_page.dart`, around the `bank_transfer_static && awaiting_payment` check), and `MyOrders` replaces an order when a stream event or a poll brings the new one. Change code only where a test proves it wrong.

## Sources

`lib/customer/pages/menu_page.dart` (banner, tap target, status label), `lib/customer/state/my_orders.dart` (stream handling, snackbars on status change), `lib/customer/pages/static_qr_payment_page.dart`, existing tests under `test/`.

## Goal

1. A cash order in `awaiting_payment` is listed with the plain status label and is not tappable. When an event arrives for the same id with `paymentMethod: bank_transfer_static` and the same status, the banner row becomes tappable and opens `static_qr_payment_page.dart` (which fetches `staticQrImage` itself). No new route call from the customer app, no new string. No snackbar is required for a method-only change (the status did not change); default: none (open decision C1).
2. A cash order with status `paid` (staff set it through the picker) is listed with the plain `paid` label ("Đã thanh toán"), is not tappable and opens no payment page; it stays in the banner until finished or cancelled like `preparing`. If the existing code treats `paid` as transfer-only anywhere (labels, a switch over method and status, the static page's "payment received" branch), fix that spot.
3. A static order that staff switch back to cash (`staff-switch-to-cash`, status stays `awaiting_payment`) while its payment page is open already shows the "switched to cash" state through the existing path; add a test only if none exists.

## Non-goals

A customer route or button for cash -> transfer, backend or contract changes, new strings or ARB edits, the cart.

## Tests written with the change

Widget or state tests with a fake client and stream: cash `awaiting_payment` not tappable; the same id arriving as static becomes tappable and opens the static page; cash `paid` shows the `paid` label, no tap target and no snackbar spam; no `customerKey` appears anywhere in the event handling; existing tests stay green.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above | `make test`, `make analyze`, `make format-check`, `make boundaries` (gates) |
| No restaurant import, no new dependency | `code-reviewer` (review) |
| A real phone sees the row change when staff tap the switch | owner acceptance, "unverified" until done |

## Open owner decisions (defaults used if unanswered)

- **C1. Decided 2026-12-30:** yes, the customer gets a snackbar when staff change the payment method of their order (see "Owner answers").

## Owner answers (2026-12-30)

- **C1, snackbar: yes.** When an event shows that the same order id changed `paymentMethod` with the same status, `MyOrders` fires one `SnackBar`, in the same place as the existing status-change snackbars: to transfer, "Đơn #{id}: quán đã đổi sang chuyển khoản, vui lòng thanh toán" (vi draft); to cash, "Đơn #{id}: quán đã đổi sang tiền mặt" (vi draft). Two new strings in **all 10** `app_*.arb` (placeholder `id`); `vi` is a draft awaiting acceptance, the other 9 are unverified machine drafts; commit the regenerated `app_localizations*.dart`. Add `shared` to `scopes`. Tests: the snackbar fires once on a method-only change, never on the first load or on a status change, and not twice for the same event.
