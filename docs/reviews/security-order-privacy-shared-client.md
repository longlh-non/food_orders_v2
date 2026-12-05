---
task: order-privacy-shared-client
status: passed
p0: 0
p1: 0
---

# Security review: order-privacy-shared-client

Gates: see `docs/reviews/execute-order-privacy-shared-client.md`.

## Result: P0 0, P1 0, P2 2

Checked and clean:

- The key and the token never reach an exception message, `toString`, a log line, the URL or `Authorization`.
- `placeOrder` validates the key with `^[A-Za-z0-9_-]{43}$`, so the comma-joined `X-Order-Keys` header can't be split or used to inject another header.
- Refused streams never retry: 401 and 403 on the staff stream; 400, 404 and 503 on the customer stream.
- Cancelling a stream aborts the request in flight, or ends the reconnect wait.
- No subscription leaks.
- `lib/shared` imports neither app.

## Deferred

- **P2-1:** a signed-out restaurant tab keeps the feed and its cache in memory until a reload. Nothing is shown on screen. → `order-privacy-restaurant-feed`: any sign-out (explicit or 401) must stop the feed and clear the list.
- **P2-2:** the stopgap `_customerKeys` map has no limit. → it is replaced by `order-privacy-customer-pages`.

## Notes

- **`pubspec.yaml`:** it still allows `http: ^1.2.2`, while `AbortableRequest` needs 1.5 or later. The lock file pins 1.6.0. Raising the lower bound needs owner approval (dependency rule).
- **`order-privacy-customer-state`:** keys read back from `localStorage` must be re-checked with the same regex. Otherwise a corrupt entry causes a permanent 400 and polling.

## Unverified

- That a browser `fetch` is aborted mid-body and frees the server slot.
- That the server ends an open staff stream on logout or expiry. The backend re-checks the session at every event and ping, per `staff-orders-feed-backend`.
