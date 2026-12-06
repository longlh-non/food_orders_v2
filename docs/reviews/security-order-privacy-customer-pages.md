---
task: order-privacy-customer-pages
status: passed
p0: 0
p1: 0
---

# Security review: order-privacy-customer-pages

Gates: see `docs/reviews/execute-order-privacy-customer-pages.md`.

## Result: P0 0, P1 0, P2 1

- **No staff feed:** the customer app never reads `GET /orders` or `/orders/stream`; grep of `lib/` finds those only in the restaurant code and the shared client. `OrderRepository.refresh()` can no longer send a customer request.
- **Key handling:** `keyFor` is used only to build the `X-Order-Key` header (through `fetchQr`, `switchToCash`, `renewPayment`) or to compare with null. Pages pass only the order id; no `RouteSettings`, name or arguments, so nothing reaches the URL or history. No log, SnackBar or error text carries a key; `_requireKey` throws a fixed message.
- **Pairs stay consistent:** an order's id and key come from one stored pair; the reply's id and key are taken from the same response.
- **No key for an order that wasn't created:** a 400, 409, 429 or 503 throws before the pairs change.
- **Refresh after adoption:** it only calls your own backend with validated key strings, and each pass needs a pair this tab hasn't merged, so it can't loop (bounded by the 20-pair cap).
- **Test hooks** aren't called from production code; script with page access could already read `localStorage`.
- **Demo:** dev only; the customer pane is less privileged than before.

## Deferred (P2)

- `_notFoundHere` stays set for the page's life even if the server later returns the order. Not a leak. Recorded in `public-site-customer-cart-errors`.

## Unverified

A real browser (streaming with `X-Order-Keys` through Caddy and on iOS Safari); that the deployed proxy never logs request headers; that dart2js doesn't expose the test hooks.
