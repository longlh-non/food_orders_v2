---
task: order-privacy-customer-pages
status: passed
p0: 0
p1: 0
---

# Review: order-privacy-customer-pages (code-reviewer)

## Changed paths

- `lib/customer/main.dart`, `pages/menu_page.dart`, `pages/cart_page.dart`, `pages/payment_qr_page.dart`, `pages/static_qr_payment_page.dart`, `state/my_orders.dart`: every customer screen now reads `MyOrders` (the customer's own orders, by key). `main.dart` starts it. The cart awaits `MyOrders.placeOrder`, which stores the key before the cart clears and the payment page opens. Both payment pages send `keyFor(orderId)` as `X-Order-Key`; a missing key or a 404 shows `customerOrderNotFoundHere`; a stored key whose order isn't loaded yet shows a spinner.
- `lib/dev/demo.dart`: the customer pane uses `MyOrders`; the restaurant pane keeps the staff feed. The panes no longer share an order cache.
- `lib/shared/api/order_repository.dart`, `order_api_client.dart`: dead customer code removed (`_customerKeys`, `placeOrder`, `switchToCash`, `renewPayment`, the key-based `refresh` branch, `fetchMyOrders`; `MyOrders.track`).
- Follow-ups done: refresh after adopting another tab's pairs, `_pruneToPairs` clearing `_mergedAt`, a dispose test with a held POST, two unit tests of `fetchMyOrdersWithIds`.
- Tests: nine files adapted to `MyOrders`; new tests for the key header on the QR, switch and renew calls, not-found, and the first-pass snackbar.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test`, `make format-check`, `make boundaries`, `make check` | 0 | `cpages-*.log` |
| `make check` (final, after the doc-comment fix; +1156, backend +1166) | 0 | `cpages-final-check.log` |

## Findings: P0 0, P1 0, P2 5

- **P2-1:** the new "key stored, order not loaded" spinner has no test, and neither it nor the not-found text is in the 360 px / x2.0 loops. **Deferred** to `public-site-customer-cart-errors`.
- **P2-2:** the spinner lasts while the server is unreachable (or a reply is incomplete); the not-found flag is sticky for the page's life. The Menu button is always shown, so the customer is not trapped. **Deferred** (optional retry button).
- **P2-3:** `MyOrders.placeOrder` awaits `start()`, which awaits the first `GET /my-orders`, and the client has no request timeout, so a hung load can leave the cart in "placing" for a returning customer. **Deferred** to `public-site-customer-cart-errors`, which edits the same code.
- **P2-4:** stale `[fetchMyOrders]` doc references. **Fixed** (`order_api_client.dart`).
- **P2-5:** test hooks (`setApiForTest`, `setClockForTest`, `seedForTest`, `mergeMarksForTest`) live in the production class. They are `@visibleForTesting`; `clearForTest` doesn't reset the API or clock, each suite does. **Accepted.**

Confirmed by the reviewer: every goal and follow-up is met; `lib/customer` has no `OrderRepository`, `fetchOrders`, `streamUpdates` or restaurant import; the key header is tested on every key route; no removed test left a behaviour uncovered; the refresh after adoption can't loop.

## Decisions made during the work

- **Test hooks on the `MyOrders` singleton**, not a parameter on every page: avoids threading a new argument through the menu, cart and both payment pages, and matches how tests already reset singletons.
- **Two states on the payment pages:** order loaded but key missing is "not found here"; key stored but order not loaded is a spinner ("Đang kiểm tra thanh toán…"), because the store either loads the order or drops the key.
- **A 404 on the QR, switch or renew sets a sticky not-found flag,** because a rejected key stays rejected.
- **`OrderRepository.placeOrder` and `OrderApiClient.fetchMyOrders` removed** (nothing in `lib` used them any more); `fetchMyOrdersWithIds` is the one `MyOrders` uses.
- **The `CLAUDE.md` line naming `streamUpdates` was not edited;** it stays assigned to `public-site-docs` (approved 2026-12-06).
- **Tests changed or removed:** the repository's `placeOrder`, `switchToCash`, `renewPayment` tests went with the code (equivalents are in `my_orders_test.dart`); `fetchMyOrders` tests moved to `fetchMyOrdersWithIds`; in "is absent without an active order of this browser" the foreign order is no longer seeded, since the banner can't see another browser's order (same assertion).

## Unverified

- Live updates after a reload on a real phone; the payment pages over Caddy; iOS Safari fetch streaming with the key header.
- That the live proxy never logs request headers.
