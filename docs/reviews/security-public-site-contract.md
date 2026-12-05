---
task: public-site-contract
status: passed
p0: 0
p1: 0
---

# Security review: public-site-contract

Gates: see `docs/reviews/execute-public-site-contract.md`.

## Round 1 findings (P0 0, P1 1, P2 5)

- **P1-1: the abuse limits don't stop one internet attacker from filling the order store.** Cash orders never meet a cap and go straight to the kitchen.
  - **Single IPv4 address:** 20 orders per 10 minutes fills the 10,000-order store in about 3.5 days.
  - **IPv6 at `/64` buckets:** a `/56` holds 256 buckets, which fills the store in about 20 minutes.
  - **Address table eviction:** the table drops its oldest entry at 10,000 addresses. A `/48` holds more than 10,000 `/64`s, so an attacker can make the table evict their own counters.
  - **Result:** "Order storage is full" for everyone, until the owner deletes rows by hand.
  - **Fix:**
    - count IPv6 per a wider prefix;
    - add a global ceiling on accepted orders;
    - never evict an address that is still inside its window;
    - add this to Known limitations.
- **P2-1:** one client can take all 200 stream slots with fake keys. This is the same issue as the code review's P1-1. Fix: a per-address stream cap, or refuse a stream when no key matches.
- **P2-2:** a shared bucket (the shop's wifi NAT, or a `TRUSTED_PROXIES` value that doesn't match the real proxy) means 20 requests from anyone block all ordering. The contract should say so plainly.
- **P2-3:** PS-8 claims nobody can probe which order ids exist. That is not true: ids are `millisecondsSinceEpoch`, and a `POST` with an existing id answers 409. Reword the claim.
- **P2-4:** `_publish()` returns the same map that the stream sends. If the code adds `customerKey` to the `POST` reply by changing that map, every stream leaks the key. Require the reply to be a copy, plus a test that no stream ever carries `customerKey`.
- **P2-5:** the customer-host allow-list (PS-17) and the restaurant site keeping the gate (PS-18) are not in `CLAUDE.md`.

## Unverified (real environment)

- Caddy 2.6.2 replaces, rather than appends to, a client's own `X-Forwarded-For`.
- Docker with IPv6 through docker-proxy: every IPv6 client may share one address.
- iOS Safari streaming with custom headers.

## Re-review 1 (after fix round 1)

**Earlier findings:** P2-2 to P2-5 are fixed. P1-1 is not fixed (see P1-A and P1-B). P2-1 is partly fixed.

**New findings: P0 0, P1 2, P2 3.**

- **P1-A: the global ceiling counts stored orders but is checked before the body is read.** Parallel requests all see the same count. 256 `/56` buckets × 20 = 5,120 orders in one burst. Fix:
  - reserve a slot when the ceiling is checked (stored plus in-flight), or check again right before the insert in the same synchronous step;
  - add a parallel-requests test.
- **P1-B: `order-abuse-limits-backend.md` and `order-key-backend.md` still specify the old, unsafe limiter.** That includes `/64`, eviction, no ceiling, and no stream 404 or per-address cap.
- **P2-A:** a cheap global outage. Contract text should cover:
  - the cost (about 3 addresses);
  - that the fake orders are real kitchen orders;
  - that a restart clears the counters;
  - a once-per-window log line "global order ceiling reached".
- **P2-B:** one key can hold all 200 slots, and 4 per address starves NAT customers. Fix:
  - a per-key (per-order) cap;
  - a higher per-address cap;
  - the app polls `GET /my-orders` with backoff on a 503 or 404.
- **P2-C:** a `/56` may be shared by unrelated mobile users. Add this to the NAT caveat.

## Re-review 2 (after fix round 2)

**P1-A, P1-B, P2-A, P2-B and P2-C are fixed.** The reservation is race-free: one isolate, synchronous sqlite3 after the only `await` (the body read). "429 not counted" opens no bypass, and the client fallback causes no request amplification. **P0 0, P1 0, P2 2.**

### Deferred follow-ups

Apply before `order-abuse-limits-backend` runs:

- **P2-1:** a slow or never-finished body holds a ceiling slot indefinitely, and the deployed Caddy has no `read_body` timeout. Fix in that card:
  - a body-read deadline in the backend, e.g. 10 s, after which the request answers 400/408 and its slot is given back; or a cap of about 2 concurrent in-flight `POST /orders` per address;
  - tests;
  - optionally Caddy `timeouts { read_body 10s }`, which needs owner approval.

  Update the Known limitations text "holds a slot until the connection ends".
- **P2-2:** this is the same issue as code-review P2-C (stream exhaustion with about 67 orders from about 7 addresses), and the line "every stream slot costs a real stored order" understates it. Fix both together.

### Unverified

- Caddy 2.6.2 behaviour: whether it has a body timeout, whether it streams request bodies, and whether it replaces `X-Forwarded-For`.
- Whether `shelf_io` times out a request body.
- IPv6 traffic through docker-proxy.
- iOS Safari streaming with custom headers.
