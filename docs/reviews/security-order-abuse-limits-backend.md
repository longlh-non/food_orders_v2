---
task: order-abuse-limits-backend
status: passed
p0: 0
p1: 0
---

# Security review: order-abuse-limits-backend

Gates: see `docs/reviews/execute-order-abuse-limits-backend.md`.

## Result: P0 0, P1 0, P2 2

Checked and found clean:

- `X-Forwarded-For` is used only from trusted peers, and only its rightmost entry. Unreadable values fall back to the peer. IPv4-mapped addresses are normalised. IPv6 is bucketed per /56.
- The ceiling holds under parallel requests: a slot is reserved, given back exactly once, and checked again synchronously before the insert.
- Eviction never resets a live counter. Memory is bounded.
- The static cap sits at the right point in the check order.
- The stream backstop is never released twice.
- No address, header value or count is echoed, logged or stored.
- The two log lines are rate-limited.

## Findings

- **P2-1:** the 408 answer and the 10 s deadline are not in the contract. Fixed in round 1 by answering 400. The stale Known-limitations sentence is deferred to `public-site-docs`.
- **P2-2:** requests that count nothing keep entries live. Fixed in round 1; this is the same as code-review P2-2.

## Unverified (real environment)

- Each phone gets its own bucket behind Caddy (systemd) and behind the dev nginx.
- Docker needs `order-abuse-limits-deploy-config` before the server is reachable.
- After a slow-body refusal, the socket stays open, but no ceiling slot is held.
- A wall clock that steps backwards could keep the limits closed for the length of the step. A monotonic clock would avoid this; deferred.

## Re-review 1 (after fix round 1)

**No P0 or P1, and no new finding with a concrete path.**

- **P2-1** (the slow-body answer is now 400) and **P2-2** (refused requests no longer create or refresh address entries) are fixed.
- Detached buckets give no bypass. `bucketFor`, `countAttempt` and `tryOpen` run in one synchronous step.
- `uncountAttempt` only ever undoes that request's own attempt.
- Nothing about an address is echoed, logged or stored.

**Note:** filling the table with live entries still takes 10,000 distinct addresses or IPv6 /56s, at one counted attempt each per 10 minutes. That isn't feasible from the shop wifi, and it costs far more than the already-accepted outage from the global ceiling (PS-23). Accepted.
