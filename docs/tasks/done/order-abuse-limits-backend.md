---
executor: task-executor
scopes: [backend]
workKinds: [backend, quality-gate]
blockedBy: [staff-orders-feed-backend, order-key-backend]
securityReview: required
---

# Backend: per-client rate limit and global ceiling on `POST /orders`, cap of unpaid static orders, stream backstop, `TRUSTED_PROXIES`

**`CLAUDE.md` wins if this card and `CLAUDE.md` ever disagree.** (Updated in review round 2 of `public-site-contract`, 2026-12-04, to match the contract: `/56`, no eviction inside the window plus the overflow bucket, the PS-23 ceiling with the reservation, 429 not counted, the per-address stream backstop.)

Planned 2026-12-04. Contract and decisions PS-12 to PS-16 and PS-23 in `public-site-contract` and `CLAUDE.md` ("Size limits"); use the **numbers the owner chose**, as named constants: 20 `POST /orders` per 10 minutes per address, a global ceiling of 60 per 10 minutes, global 30 and per-address 5 unpaid static orders, a per-address backstop of 32 open customer streams. Runs after `staff-orders-feed-backend` to keep edits of `orders_api.dart` in one line, and after `order-key-backend` because the stream backstop (Goal 7) builds on that card's stream cap code (`CustomerStreamSlots`). Security review required: request parsing of `X-Forwarded-For`, network exposure. **No new dependency** (if the owner picked the Caddy-module option in PS-12 instead, stop: this card is replaced by an approved proxy card).

## Sources

`backend/lib/orders_api.dart` (`POST /orders` check order), `backend/bin/server.dart` (settings read at start, startup lines, `BIND_ADDRESS`), `backend/lib/staff_gate.dart` (how the existing in-memory lock and `Retry-After` are done), `backend/lib/shop_settings.dart` (rules for env values), `dev/nginx.conf` (`X-Forwarded-For $proxy_add_x_forwarded_for`, appends), `dev/Caddyfile`, `deploy/Caddyfile`, `deploy/docker/Caddyfile` (`reverse_proxy` sets `X-Forwarded-For`), shelf's `shelf.io.connection_info` request context.

## Goal

1. **Client address** (new small file, e.g. `backend/lib/client_address.dart`, pure and unit-tested): the TCP peer address from `shelf.io.connection_info`; if the peer is in `TRUSTED_PROXIES`, the **rightmost** entry of `X-Forwarded-For` (all header lines joined, trimmed, parsed with `InternetAddress.tryParse`); a missing or unparsable entry from a trusted peer falls back to the peer (one shared bucket, never an attacker-chosen one). An untrusted peer's `X-Forwarded-For` is ignored, and the first time that happens the backend prints one line "X-Forwarded-For from an untrusted peer ignored; check TRUSTED_PROXIES" (no address, no header value). **Bucket key: the IPv4 address, or the IPv6 `/56`** (PS-14; a `/56` holds 256 `/64`s, so `/64` buckets would let one attacker multiply the limit).
2. **`TRUSTED_PROXIES`** read at start (comma-separated IP addresses; empty or unset = `127.0.0.1,::1`; an invalid entry makes the whole value fall back to the default with a startup line naming the variable only). Startup line: `trusted proxies: N`.
3. **Address table** (in memory, injectable clock, bounded): at most 10,000 tracked addresses. **An entry still inside its 10-minute window is never evicted** (nor one that still has a counted unpaid static order or an open customer stream); only entries with no attempt in the last 10 minutes may be dropped. When the table is full of live entries, every new address shares **one overflow bucket** with the normal limits. The table and the overflow bucket key all three per-address limits: the rate limit (4), the unpaid static cap (6) and the stream backstop (7). Lost on restart (accepted).
4. **Per-client rate limit** (PS-13): checked **before the body is read**; 20 per 10 minutes, sliding window; every `POST /orders` that passes the check counts, also one refused later with 400, 409 or 503. **A request refused with 429 (by this limit or the ceiling) is not counted.** Over the limit -> 429 "Too many orders, try again later" with `Retry-After` (whole seconds, at least 1).
5. **Global ceiling** (PS-23), in memory, one sliding 10-minute window for all addresses: at most 60, counting **stored orders plus requests in flight**.
   - A request that passes both 429 checks **reserves** a slot at once (before the body is read), so parallel requests can't all pass on the same count.
   - A request refused later (400, 409, 503) or failing (500, an exception, a dropped connection or a body read that throws) **gives its slot back** (a `try` / `finally` around the handler; exactly once).
   - A stored order **keeps** its slot for 10 minutes from the moment it was stored.
   - **Second check at the insert:** right before the `INSERT`, in the same synchronous step (no `await` between that check and the `INSERT`; today the only `await` in the handler is the body read, keep it that way), check again that fewer than 60 orders were stored in the window, then turn the reservation into the stored order's slot. Over -> the same 429.
   - Over the ceiling -> 429 "Too many orders, try again later" with `Retry-After`. The first refusal in each 10-minute window prints one line `global order ceiling reached` (no address, no count, no request data).
6. **Unpaid static cap** (PS-15), in the check order written by the contract (after "not set up", before the duplicate id): global = `SELECT COUNT(*) FROM orders WHERE status = 'awaiting_payment' AND payment_method = 'bank_transfer_static'`; per address = ids of static orders that address placed since start, kept on its address-table entry (or the overflow bucket), an id counted only while that order is still `awaiting_payment` (re-checked against the database). Over either: 503 "Too many unpaid transfer orders" (fixed text). Cash orders are never refused by this cap.
7. **Per-address stream backstop** (PS-16): at most 32 open `GET /my-orders/stream` connections per client address (same key, table and overflow bucket), checked before the hijack next to the per-order cap and the total of 200 that `order-key-backend` added; over it 503 "Too many open streams" (the same fixed text); a closed stream frees its place. (It lives here, not in `order-key-backend`, because the client address is made by this card.)
8. All new answers are fixed texts; no address, header value or count is echoed or logged per request.

## Non-goals

Caddy or `dev/**` changes; the Docker setting (`order-abuse-limits-deploy-config`); limits on other routes (apart from the stream backstop, Goal 7); auto-expiry of static orders (PS-22); storing client addresses in the database or the status log (CLAUDE.md: never an IP there).

## Tests written with the change

- Client address: no proxy -> peer; trusted peer with `X-Forwarded-For: 1.2.3.4` -> `1.2.3.4`; with `9.9.9.9, 1.2.3.4` -> `1.2.3.4` (rightmost, nginx-appended case); untrusted peer with a forged header -> the peer, and the one-time line printed once; trusted peer with garbage -> the peer; **two IPv6 addresses in one `/56` (in different `/64`s) share a bucket, an address in another `/56` doesn't**.
- `TRUSTED_PROXIES`: unset, empty, valid list, an invalid entry (falls back, prints the name only).
- Rate limit: the N-th POST in the window passes, N+1 is 429 with `Retry-After`, after the window it passes again; a 400 body counts; **a 429 is not counted** (keep posting while refused, then after the window exactly N pass again); another address is unaffected; the limiter answers before the body is read (a body stream that throws is never touched).
- Address table (small injected cap): **an entry inside its window is never evicted** when the table is full; once full of live entries, new addresses land in the **overflow bucket** and share its limit; an entry with no attempt in the window is dropped to make room; an address with a counted unpaid static order or an open stream is not dropped; memory stays at the cap.
- Global ceiling (small injected ceiling): the ceiling-th stored order passes, the next is 429 with `Retry-After` from any address; a request refused later (400, 409 duplicate, 503) gives its slot back, so the next valid order still passes; a body read that throws gives the slot back; **N parallel posts (started together, e.g. `Future.wait`, each from a different address, each with a body that completes only after all have passed the first check) store at most the ceiling** (with the real constant: at most 60), the rest get 429; cancelling a stored order does not free its slot; the `global order ceiling reached` line is printed once per window, with no address or count.
- Static cap: global cap reached -> 503 for static, cash still 200; after staff confirm or cancel one, a new static order passes; per-address cap with injected small numbers; the per-address count drops when an order leaves `awaiting_payment`; the overflow bucket shares one per-address count.
- Stream backstop (small injected number): the next stream from the same address over the backstop is 503 before the hijack; another address is unaffected; a closed stream frees its place.
- Existing tests unchanged except where they post many orders (they get high limits through the constructor seam, named in the review).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make backend-test` exit 0 (gate) |
| The ceiling holds under parallel posts (reservation plus the synchronous second check); no `await` between that check and the `INSERT` | `make backend-test` (the parallel test); `security-reviewer` (review) |
| Gates | `make backend-analyze`, `make format-check` exit 0 |
| `X-Forwarded-For` is trusted only from listed peers; memory is bounded without evicting live entries; nothing is echoed or stored about addresses | `security-reviewer` (review) |
| Real per-client separation behind Caddy (systemd and Docker) and behind the dev nginx | owner acceptance with two phones, "unverified" until done |
| Whether the chosen numbers (20 per address, 60 in total, per 10 minutes) suit a busy hour on the shop's wifi | owner acceptance |
