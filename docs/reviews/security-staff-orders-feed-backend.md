---
task: staff-orders-feed-backend
status: passed
p0: 0
p1: 0
---

# Security review: staff-orders-feed-backend

Gates: see `docs/reviews/execute-staff-orders-feed-backend.md`.

## Result: P0 0, P1 0, P2 2

The list and the stream can't be read without a live session:
- a missing, empty, repeated, unknown, expired or ended token gets 401;
- password headers are never read, so they are never counted and never answer 429;
- when staff routes are disabled, the answer is 403;
- the production gate is wired with sessions.

The re-check is race-free: one isolate and synchronous validation. It fails closed, and nothing is written after the end. The token never appears in the stream, the logs, stderr or error bodies. The customer stream is unchanged.

## Deferred

- **P2-1:** there is no cap on staff streams per session, and every event re-validates each staff stream. Only a holder of a valid token can use this. It is the same as code-review P2-2.
- **P2-2:** only the write side closes, so a client that ignores the close holds one file descriptor. Accepted.

## Unverified

- Long-lived streams through the real proxy.
- How the proxy handles a half-closed connection.
