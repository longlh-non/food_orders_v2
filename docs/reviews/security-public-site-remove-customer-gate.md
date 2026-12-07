---
task: public-site-remove-customer-gate
status: passed
p0: 0
p1: 0
---

# Security review: public-site-remove-customer-gate

Gates and checks: see `docs/reviews/execute-public-site-remove-customer-gate.md`.

## Result: P0 0, P1 0, P2 5

What an anonymous internet visitor can now do on the customer host, as read from the files (nothing was run):
- **Routes:** only the allow-listed customer routes. The `route { }` order is intact: cross-site 403, 64 KB limit, the two matchers and forwards, then 404 from Caddy. Staff login, `GET /orders`, `GET /orders/stream`, the export, `PATCH`, menu writes, `confirm-payment` and `staff-switch-to-cash` all answer 404. Every route that returns an order needs a key.
- **Static files:** only the customer web build. `file_server` has no `browse`; the restaurant build, `backend/data`, `.env` and source maps are not reachable.
- **Restaurant host:** `import demo_gate` is still on it; the gate isn't skipped through the customer host's name (Caddy routes by Host; an unknown Host matches no site). With the credentials unset, the gate fails closed.
- **Client address:** Caddy 2.6.2 without `trusted_proxies` overwrites a client-sent `X-Forwarded-For`; the backend reads the rightmost entry, so a forged header gives no fresh bucket. Docker's `TRUSTED_PROXIES` (`172.30.0.10`) matches Caddy's fixed address; systemd relies on the backend's loopback default. A mismatch fails safe, to one shared bucket.
- **No new directive, module or `trusted_proxies`.**

## Findings

- **P2 (fixed):** the comments gave only the rollback; now they also say the change must not be deployed before the new backend and both web builds are live (an old backend would accept client prices with no key and no limits on the open host).
- **P2 (fixed):** the cross-site comment said old clients are "not affected"; it now says browsers without `Sec-Fetch-Site` (for example Safari before 16.4) are not stopped on the customer host, and that `same-site` passes.
- **P2 (deferred, `public-site-docs`):** `same-site` requests pass the guard (a page on a sibling subdomain could post orders). Low impact; refuse it too if some subdomain ever runs untrusted content.
- **P2 (deferred, own card):** Caddy 2.6.2 has no default read-header timeout, so a slow-connection attack now works against the public host. A `servers { timeouts }` block is a new directive, outside this card.
- **P2 (owner check after deploy):** if Docker's userland proxy hides client addresses (mainly IPv6), every customer shares one bucket (20 orders per 10 minutes, 32 streams, 5 unpaid static orders). Check from two real addresses.

## Unverified

Caddy parse and adapt; the curl checks; real browser and phone behaviour; the address the backend sees behind Docker.
