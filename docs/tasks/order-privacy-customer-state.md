---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: [order-privacy-shared-client]
securityReview: required
---

# Customer state: keep this browser's order keys and follow only its own orders

**`CLAUDE.md` wins if this card and `CLAUDE.md` ever disagree.** (Updated in review round 2 of `public-site-contract`, 2026-12-04: the client rule for a refused customer stream.)

Planned 2026-12-04. Contract in `public-site-contract` (PS-4, PS-6, PS-7, PS-9; storage key `food_orders_customer_orders`). Security review required: a secret in browser storage, HTTP calls with it.

## Sources

`lib/customer/state/my_orders.dart` (today: an in-memory set of ids, lost on reload), `lib/customer/api/payment_client.dart` (`fetchQr` must send the key), `lib/shared/locale_storage*.dart` and `lib/restaurant/state/staff_session_storage*.dart` (the conditional-import `localStorage` shim pattern; copy the pattern into `lib/customer/`, do **not** import the restaurant files, invariant 1), `lib/shared/api/order_api_client.dart` after `order-privacy-shared-client`, `lib/customer/pages/menu_page.dart`, `payment_qr_page.dart`, `static_qr_payment_page.dart`, `cart_page.dart` (to see what they read from `OrderRepository` today: `orders`, `refresh`, `switchToCash`, `renewPayment`, `placeOrder`).

## Design (plain words)

Today the customer app downloads **every** order and the live stream of **every** order, then filters by the ids in `MyOrders`. After this work the server only gives a customer its own orders, so `MyOrders` becomes the customer's own small order store: it remembers `{id, key}` pairs (in `localStorage`, so a reload keeps them), loads those orders with `GET /my-orders`, and listens to `GET /my-orders/stream` for them. Still one `ChangeNotifier` singleton; the pages listen with `addListener` / `ListenableBuilder` as before. No new package.

## Goal

1. **Storage shim** in `lib/customer/state/` (`order_key_storage.dart` + `_stub` + `_web`, conditional import like the locale shim): read / write a JSON list `[{"id": ..., "key": ...}]` under `food_orders_customer_orders`. Unreadable or malformed -> empty list (and the web side removes the bad value). Blocked storage -> works until reload. The VM stub stores nothing.
2. **`MyOrders`** (same file, same singleton name, so callers move little):
   - `start()`: reads the stored pairs, calls `fetchMyOrders`, opens `streamMyOrders` for the current keys. Idempotent.
   - `placeOrder(Order)`: calls the client, stores the returned key **before** notifying, merges the server copy, reconnects the stream with the new key set.
   - `orders` (newest first), `contains(id)`, `keyFor(id)` (for `PaymentClient.fetchQr`), `refresh()` (one `fetchMyOrders`), `switchToCash(id)`, `renewPayment(id)` (send the key, merge the reply).
   - Pruning (PS-6): at most 20 pairs (oldest dropped); a pair the server no longer returns is dropped (after a **successful** `fetchMyOrders`, never after a network error); an order that ended more than 24 h ago (phone clock) is dropped.
   - Reconnect: changing the key set cancels the old stream subscription first (no leak).
   - **Refused stream** (PS-16, CLAUDE.md "Customer order key", "When the stream is refused"): on a stream **503** ("Too many open streams"), poll `GET /my-orders` every 15 s at first, backing off to every 30 s, and try the stream again at most once per poll; never retry the stream every 2 s. On a stream **404**, refetch `GET /my-orders` once (its 200 drops the keys the server no longer returns, as in the pruning rule) and open **no** stream while no keys are left; if keys remain, open the stream again with them; if the refetch fails, drop nothing and poll as for a 503. The poll timer is cancelled by `dispose` / a key-set change (no leaked timer).
   - The key never appears in `toString`, `debugPrint`, an exception message or the UI.
3. **`PaymentClient.fetchQr(orderId, {required String key})`** sends `X-Order-Key`; a 404 stays `PaymentFailure.notFound`.

## Non-goals

Switching the pages over (`order-privacy-customer-pages`), cart error messages (`public-site-customer-cart-errors`), the restaurant, backend, any recovery of orders after the storage is cleared (PS-9).

## Tests written with the change

- Storage: round trip; malformed JSON, wrong types, a pair with a short key -> empty / skipped; the stub on the VM stores nothing.
- `start()` with two stored pairs -> one `GET /my-orders` with both keys, stream opened with both; `orders` holds what the server returned.
- `placeOrder` stores the key, merges the order and reconnects the stream with three keys; the old subscription is cancelled.
- Refused stream (fake clock): a 503 -> polls `GET /my-orders` at 15 s, then backing off up to 30 s, never a stream retry within 2 s, the stream tried again at most once per poll; a 404 -> one refetch, keys missing from its 200 dropped, no stream opened when none are left, the stream reopened when some remain; a 404 followed by a failed refetch drops nothing and polls; the poll timer is cancelled on a key-set change.
- Pruning: 21st pair drops the oldest; a pair missing from a successful reply is dropped; a network error drops nothing; an order finished 25 h ago is dropped, one finished 23 h ago kept.
- `switchToCash` / `renewPayment` / `fetchQr` send the right key for that id; a 404 leaves state unchanged.
- No key in `toString` or any thrown message.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check`, `make boundaries` exit 0 |
| Keys only in `localStorage` and the request headers; no leak in logs or UI | `security-reviewer` (review) |
| No leaked stream subscription or poll timer | `code-reviewer` (review) |
| A reload on a real phone keeps "Đơn của bạn" | owner acceptance (after the pages card), "unverified" until done |

## Follow-ups from the `order-privacy-shared-client` review (2026-12-05)

- **Re-check stored keys:** every key read from `localStorage` must be re-checked with `^[A-Za-z0-9_-]{43}$` before it is sent. Drop any that fail. A script on the origin can write `localStorage`, and one corrupt entry would otherwise cause a permanent 400 and polling.
