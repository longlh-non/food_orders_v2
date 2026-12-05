---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: [order-key-backend, staff-orders-feed-backend]
securityReview: required
---

# Shared client: order keys, `/my-orders`, and the staff session on the order list and stream

**`CLAUDE.md` wins if this card and `CLAUDE.md` ever disagree.** (Updated in review round 2 of `public-site-contract`, 2026-12-04: the client rule for a refused customer stream.)

Planned 2026-12-04. Contract in `public-site-contract` (PS-4, PS-10, PS-11). The client side of invariant 3 for `order-key-backend` and `staff-orders-feed-backend`. Security review required: HTTP calls, a new secret, JSON parsing.

## Sources

`lib/shared/api/order_api_client.dart` (`fetchOrders`, `placeOrder`, `switchToCash`, `renewPayment`, `_paymentCall`, `_orderCall`, `streamUpdates`), `lib/shared/api/order_repository.dart` (`init`, `refresh`, `_merge`, the singleton), `lib/shared/models/order.dart` (`Order.fromJson` must ignore `customerKey`), `lib/restaurant/state/staff_session_controller.dart` (only to see how `headers` and `endLocally(token:)` are shaped; shared code must not import it), tests under `test/shared/` and `test/` that use `MockClient`.

## Design (plain words)

- The customer-only calls are added to the shared `OrderApiClient`, next to the customer calls it already has (`switchToCash`, `renewPayment`), because they reuse its private order parsing and SSE reader. Trade-off: shared code holds calls only the customer uses (invariant 2 leans the other way), but moving the SSE reader out would be a new layer for one caller. Revisit if the file grows.
- The SSE reader keeps using `package:http` (fetch streaming on the web), **not** `EventSource`, so headers can be sent (PS-4).
- `OrderRepository` stops starting itself: the restaurant starts it with its staff headers after sign-in (next cards). It stays a plain `ChangeNotifier` singleton.

## Goal

1. `placeOrder(Order)` returns the server's order **and** its `customerKey` (a small record or class, e.g. `({Order order, String key})`); a 2xx without a 43-character base64url `customerKey` is an invalid reply (`OrderRequestException`). The key is never put in an exception message or `toString`.
2. `fetchMyOrders(List<String> keys)` -> `GET /api/my-orders` with `X-Order-Keys`; `streamMyOrders(List<String> keys)` -> `GET /api/my-orders/stream`, same parser as today. **Refused stream (CLAUDE.md, "Customer order key", "When the stream is refused"):** on a **503** or a **404** the stream **stops** (no 2 s retry) and reports which one it was (a typed error or a callback), so the caller (`MyOrders`, `order-privacy-customer-state`) can poll `GET /my-orders` every 15 to 30 s with backoff on a 503, or refetch `GET /my-orders` and open no stream while no keys are left on a 404. Other failures (network drop, other 5xx) keep the 2 s retry.
3. `switchToCash(id, {required String key})`, `renewPayment(id, {required String key})` send `X-Order-Key`.
4. `fetchOrders({required Map<String, String> staffHeaders})` and `streamUpdates({required Map<String, String> staffHeaders})`: on **401 or 403** the stream **stops** (no 2 s retry loop that hammers the server) and reports it (e.g. a typed error or a callback); other failures keep the 2 s retry.
5. `OrderRepository`: replace `init()` with `start({required Map<String, String> staffHeaders, required void Function() onUnauthorized})` (fetch, then stream; idempotent for the same headers; a new call with other headers cancels the old subscription first) and `stop()` (cancels the subscription and clears the cache, one notification). `refresh()` uses the headers of the running feed and calls `onUnauthorized` on 401. `switchToCash` / `renewPayment` stay for now (the customer pages card removes them).
6. Callers inside `lib/` keep compiling: `lib/customer/main.dart`, `lib/restaurant/main.dart` and `lib/dev/demo.dart` call `init()` today. Change those three call sites to the **smallest** working equivalent so `make analyze` passes (the restaurant passes its current session headers if signed in; the customer stops calling it). The real wiring is `order-privacy-restaurant-feed` and `order-privacy-customer-pages`; name this temporary state in the review.

## Non-goals

Customer state and pages, restaurant UI, `PaymentClient` (customer card), backend.

## Tests written with the change

- `placeOrder` parses order + key; missing, short or non-string key -> `OrderRequestException`; the key is absent from every exception's message and `toString`.
- `fetchMyOrders` / `streamMyOrders` send exactly one `X-Order-Keys` header with the keys joined by `,`; never a query parameter.
- `streamMyOrders`: a 503 and a 404 each end the stream without retrying and report which it was (counting `MockClient`: exactly one request); a 500 or a dropped connection retries.
- `switchToCash` / `renewPayment` send `X-Order-Key`.
- `fetchOrders` / `streamUpdates` send the staff headers; a 401 ends the stream without retrying (fake clock or counting `MockClient`), a 500 retries.
- `OrderRepository.start` then a 401 -> `onUnauthorized` called once; `stop()` clears the list and cancels; `start` with new headers replaces the old subscription (no leaked subscription).
- `Order.fromJson` ignores `customerKey`.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check`, `make boundaries` exit 0 |
| No key or token in logs, messages or `toString`; no retry storm on 401, or on a customer stream 503 / 404 | `security-reviewer` (review) |
| No leaked subscription | `code-reviewer` (review) |
