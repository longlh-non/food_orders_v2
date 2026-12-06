---
executor: task-executor
scopes: [customer, shared, dev-infra]
workKinds: [flutter, quality-gate]
blockedBy: [order-privacy-customer-state, public-site-l10n-strings]
securityReview: required
---

# Customer pages: banner, payment pages, cart and demo read the customer's own orders

Planned 2026-12-04. Switches every customer screen from the shared `OrderRepository` (all orders) to the customer's `MyOrders` store (its own orders, by key). Security review required: the customer app stops reading the staff-only list; keys flow through the pages.

## Sources

`lib/customer/main.dart` (`OrderRepository.instance.init()` today), `lib/customer/pages/menu_page.dart` (`_syncStatuses`, `_myActiveOrders`, banner, snackbar), `lib/customer/pages/cart_page.dart` (`OrderRepository.instance.placeOrder` + `MyOrders.instance.track`), `lib/customer/pages/payment_qr_page.dart` and `static_qr_payment_page.dart` (`_repo.orders`, `_repo.refresh`, `_repo.switchToCash`, `_repo.renewPayment`, `_client.fetchQr`), `lib/dev/demo.dart` (one process, both panes), `lib/shared/api/order_repository.dart` (`switchToCash` / `renewPayment` become unused), the existing widget tests for these pages.

## Goal

1. `lib/customer/main.dart`: `MyOrders.instance.start()` instead of any `OrderRepository` call. The customer app no longer imports `OrderRepository`.
2. Menu page: banner and status snackbars read `MyOrders.instance.orders`; same rules as today (not ended, plus expired orders inside the renew window; the first pass after start or reload shows no snackbar). With keys now stored, the banner survives a reload (new and wanted).
3. Cart: `await MyOrders.instance.placeOrder(order)`; the payment page is opened only after the key is stored. The cart's error handling stays as today here (new texts come in `public-site-customer-cart-errors`).
4. Both payment pages watch `MyOrders`, use its `refresh`, `switchToCash`, `renewPayment`, and pass `keyFor(orderId)` to `fetchQr`. When the id has no stored key, or a key route answers 404, the page shows `customerOrderNotFoundHere` (or the reused key) instead of waiting forever.
5. Remove `switchToCash` / `renewPayment` from `OrderRepository` and the key-less customer calls from `OrderApiClient` once nothing uses them (dead code).
6. `lib/dev/demo.dart`: left pane uses `MyOrders`; the right pane's restaurant feed follows `order-privacy-restaurant-feed` if that card is done, else keep it compiling and note the gap in the review.

## Non-goals

New cart error texts, restaurant code, backend, moving `OrderRepository` out of `lib/shared/` (it is restaurant- and demo-only after this; a follow-up may move it, P2).

## Tests written with the change

- Menu page: banner shows only `MyOrders` orders; a status change from the customer stream fires one snackbar; no snackbar on the first pass.
- Cart: a successful order stores the key and opens the right payment page; a failure keeps the cart (existing tests adapted).
- Payment pages: switch to cash and renew send the key; a missing key or a 404 shows the not-found text; the QR call carries the key.
- `make boundaries` proves the customer app imports neither `lib/restaurant/` nor `OrderRepository` (a grep check in the review for the second).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check`, `make boundaries` exit 0 |
| The customer app never calls `GET /orders` or `/orders/stream` | `code-reviewer`, `security-reviewer` (reviews) |
| Live status updates and the banner after a reload on a real phone; the payment pages over Caddy | owner acceptance, "unverified" until done |

## Follow-ups from the `order-privacy-shared-client` review (2026-12-05)

- **Remove the temporary stopgap** in `OrderRepository`: `_customerKeys`, the key-based `refresh` path, and the repository's `switchToCash` / `renewPayment`. Use the stored keys of `order-privacy-customer-state` instead.
- **`PaymentClient.paymentQr`** must send `X-Order-Key`. Without it, the old `bank_transfer` QR page gets 404.
- **`CLAUDE.md` line 340** names only `streamUpdates`; the customer now uses `streamMyOrders`. Fixing it needs owner approval for `CLAUDE.md`. Without that approval, record it for `public-site-docs`.

## Follow-ups from the `order-privacy-customer-state` review (2026-12-06)

- **Show another tab's order:** when `MyOrders._persist` adopts pairs from storage, call `unawaited(refresh())` (code P2-A), so the banner shows that order without waiting for an event. Add a test that checks `orders`, not only `ids`.
- **Prune `_mergedAt`** when a pair is dropped or capped (code P2-B).
- **Dispose test:** make the "placeOrder after dispose" test dispose while the POST is in flight, using a held `Completer` (code P2-C).
- **A direct unit test** of `fetchMyOrdersWithIds`: one malformed entry and one entry with a non-string id.
