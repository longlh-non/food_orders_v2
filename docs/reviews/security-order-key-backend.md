---
task: order-key-backend
status: passed
p0: 0
p1: 0
---

# Security review: order-key-backend

Gates: see `docs/reviews/execute-order-key-backend.md`.

## Result: P0 0, P1 0, P2 2

- **The key never leaks.** The reply is a copy, so it never reaches `_events`. `_orderFromRow` never reads the hash. It never reaches the status log, the logs, error text or `toString`. Both the `POST` reply and `/my-orders` are `no-store`, and CORS doesn't allow `x-order-key` or `x-order-keys`.
- **Key strength:** 32 bytes from `Random.secure()`, stored as an unsalted SHA-256, which is enough for a uniform 256-bit key.
- **Comparisons:** the per-order routes use `constantTimeEquals`. The indexed `IN` lookup in `/my-orders` gives no usable oracle.
- **Order of checks:** the key check runs first on all three routes. A wrong key changes no state, and its 404 is the same as for an unknown id.
- **Header parsing** is strict, and a repeated header is refused.
- **The stream filter is correct.** The cap counters are never double-released, and a refused request counts nothing.

## Deferred

- **P2-1:** until `order-abuse-limits-backend` ships the rate limit and the per-address backstop of 32, one device can place about 67 orders and fill the 200-stream total. Customers would then fall back to polling. This backend must not run on a reachable network without that card. It ships in the same release anyway.
- **P2-2:** slots held by phones that vanish; this is the same as code-review P2-1.

## Unverified

- Whether shelf_io still runs the hijack callback, and releases the slot, when the asynchronous `detachSocket` fails. A test that resets the connection right after the request would confirm it.
- How long Caddy keeps its upstream connection open after a phone vanishes.
- iOS Safari `fetch` streaming with `X-Order-Keys` (owner acceptance).
