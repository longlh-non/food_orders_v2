---
executor: task-executor
scopes: [backend]
workKinds: [backend, quality-gate]
blockedBy: [public-site-contract, menu-db3-backend-pricing]
securityReview: required
---

# Backend: the customer order key (schema step 13), `/my-orders` and the key on the customer payment routes

**`CLAUDE.md` wins if this card and `CLAUDE.md` ever disagree.** (Updated in review round 2 of `public-site-contract`, 2026-12-04: the stream 404 and the new stream caps.)

Planned 2026-12-04. Contract and decisions PS-4 to PS-9 and PS-16 in `public-site-contract`. Runs after `menu-db3-backend-pricing` only because both edit `POST /orders` in `orders_api.dart`. Security review required: new secret, new endpoints, schema step. **If PS-5 is "extend the `crypto` approval", `crypto` is already a direct dependency of `backend/` (added by the staff login); nothing is added to `pubspec.yaml`. If the owner did not extend it, store the key as is (PS-5 fallback) and do not import `crypto` for it.**

## Sources

`backend/lib/orders_api.dart` (`POST /orders`, `_switchRoute`, `renew-payment`, `payment-qr`, `_expireIfOverdue`, the hijacked `/orders/stream`, `_events`, `_publish`, `_orderFromRow`), `backend/lib/database.dart` (steps up to 12; never edit a shipped step), `backend/lib/staff_sessions.dart` (how the token is made and compared: `Random.secure()`, base64url, `constantTimeEquals` from `staff_gate.dart`), `backend/bin/server.dart` (`logRequests()`), `backend/lib/order_status_log.dart`, tests `orders_api_test.dart`, `orders_payment_*_test.dart`, `staff_sessions_test.dart`.

## Goal

1. **Schema step 13:** `ALTER TABLE orders ADD COLUMN customer_key_hash TEXT`, `CREATE UNIQUE INDEX orders_customer_key_hash ON orders(customer_key_hash)` (SQLite allows many NULLs). Update the step list comment.
2. **`POST /orders`:** makes a key (32 bytes `Random.secure()`, base64url without padding, 43 characters), stores only its hash (PS-5) in the same `INSERT`, and replies with the stored order plus `customerKey`. `_orderFromRow` never reads the hash column into the order JSON, so `GET /orders`, `_publish` and every stream event can't carry it.
3. **Key check** (one small helper): a key is valid for an order when the hash of the sent `X-Order-Key` equals the stored hash, compared with `constantTimeEquals`. Missing header, malformed value, wrong key, or an order with no stored hash -> the plain 404 "Order not found" (PS-7, PS-8).
4. **`switch-to-cash`, `renew-payment`, `payment-qr`:** the key check is the **first** step (before `_expireIfOverdue` and before the lookup that decides 409), so nothing about another customer's order is revealed or changed. Staff routes are unchanged. Logging stays `Actor.customer`.
5. **`GET /my-orders`:** parses `X-Order-Keys` (1 to 20 keys, comma-separated, each exactly 43 base64url characters, no blanks, no duplicates; else 400, fixed text), hashes each, `SELECT ... WHERE customer_key_hash IN (...)` with placeholders, newest first, `Cache-Control: no-store`.
6. **`GET /my-orders/stream`:** checked **before** `request.hijack`, in this order (each refusal is a normal response): the header rules (400), then whether any key matches a stored order (**404 "Order not found"**, the same text as the per-order routes, when none does), then the caps (PS-16, changed in contract review round 2): **at most 3 open customer streams listing any one matched order** (503 if any matched order already has 3) and **at most 200 open customer streams in total**; over either -> 503 "Too many open streams" (fixed text). The counters (per matched order id, and the total) are decremented exactly once when the stream closes, however it closes. After the hijack: the same headers, `: connected` and 30 s ping as `/orders/stream`, but only events whose order id belongs to the matched set (ids resolved once at connect). The **per-address backstop of 32** is not in this card: it needs the client address, which `order-abuse-limits-backend` (later) makes; leave the cap checks in one place so that card can add it next to them.
7. **Route order:** `/my-orders` and `/my-orders/stream` can't clash with an order id because they are outside `/orders/<id>`. Keep `/orders/stream` registered before any `/orders/<id>` route.
8. **Logs:** the key and the header never appear in a log line, error text, exception or `toString`. `logRequests()` logs the URL only, which holds no key.

## Non-goals

Changing `GET /orders` / `/orders/stream` (that is `staff-orders-feed-backend`), the rate limit and the static cap (`order-abuse-limits-backend`), Flutter code, key rotation or expiry, a "forget my order" route.

## Tests written with the change

- Step 13: a database at step 12 with orders migrates; old rows have NULL; a second start does nothing; the dated-backup note is in the comment.
- The `POST /orders` reply is a **copy** of the published order plus `customerKey`; the published event never contains the key (contract round 1, security P2-4). A test subscribes to the stream, places an order and proves that no stream event carries `customerKey`.
- `POST /orders` reply has a 43-character base64url `customerKey`; two orders never share a key; the database holds no column containing the key or its base64 / hex form (only the hash); `GET /orders` and a stream event of that order contain no `customerKey` and no hash.
- `switch-to-cash`, `renew-payment`, `payment-qr`: right key -> today's behaviour (every existing payment test passes with the key added); no header, wrong key, another order's key, a malformed key, an order from before step 13 -> 404 with the same body as an unknown id, and the order is **unchanged** (not expired by the lazy check, not switched).
- `GET /my-orders`: returns exactly the orders of the given keys, newest first, skipping unknown keys; 400 for a missing header, 0 or 21 keys, a duplicate, a 42- or 44-character key, a non-base64url character; `no-store`.
- `GET /my-orders/stream`: receives events of its own orders only (an event for another order is not written to it); 400 before hijack.
- `GET /my-orders/stream` with only unknown (well-formed) keys -> 404 "Order not found" before the hijack, with the same body as the per-order routes; with one known and one unknown key -> 200, events of the known order only.
- Per-order cap: three open streams listing order A pass, a fourth listing A gets 503 (also when it lists another order B too); a stream listing only B still passes; closing one of A's streams frees a place for A.
- Total cap (injected small): the next stream over it gets 503 and a closed stream frees its slot; a stream refused with 503 or 404 holds no slot; the counters return to zero after all streams close (no leak).
- The key appears in no captured log output and no error body.
- A cross-origin preflight does not list `x-order-key` / `x-order-keys` in `access-control-allow-headers` (same check as the staff header).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make backend-test` exit 0 (gate) |
| Gates | `make backend-analyze`, `make format-check` exit 0 |
| Only a hash is stored (or the PS-5 fallback, as the owner decided); random key >= 32 bytes; constant-time compare; no key in logs, errors, `GET /orders`, any stream | `security-reviewer` (review) |
| No existence oracle on the per-order routes | `security-reviewer` (review) |
| Step 13 never edits a shipped step | `code-reviewer` (review) |
| `fetch` streaming of `/my-orders/stream` through Caddy on a real phone | owner acceptance, "unverified" until done |
