---
task: order-privacy-customer-state
status: passed
p0: 0
p1: 0
---

# Security review: order-privacy-customer-state

Gates: see `docs/reviews/execute-order-privacy-customer-state.md`.

## Round 1: P0 0, P1 1 (functional), P2 3

- **P1 (functional key loss, no confidentiality impact):** `fetchMyOrders` silently skipped an order it could not parse (for example an unknown status), and `MyOrders._apply` then dropped that order's stored key for good. **Fixed** in fix round 1.
- **P2:** two tabs overwrote each other's key list. **Fixed.**
- **P2:** a hostile or failing server can wipe all keys with `[]`. **Deferred.**
- **P2:** the SSE client retries other failing statuses every 2 s without limit. **Deferred.**

## Re-review 1: P0 0, P1 0, no new findings

- **The P1 is closed.** An entry with a readable id but a bad body keeps its pair. A non-list or non-JSON reply drops nothing. This covers the normal load, the 404 refetch and the poll.
- **The merge is sound.** It can't loop. An adopted pair is checked on the next fetch. A pair this tab pruned doesn't come back from storage inside one write. An injected pair still has to pass the 43-character base64url check and the id rule, and the list is capped at 20.
- **No leaks.** A key appears only in the headers and in the one `localStorage` entry. `toString`, exceptions and logs hide it.
- **No retry storm.** A 400, 404 or 503 never retries faster than the 15 s, then 30 s poll.
- **Memory is bounded.**

## Deferred

- **A reply that is a clean 200 `[]`, or omits an id, still deletes that key for good.** A hostile server, or a captive portal or device on plain-HTTP wifi injecting `[]`, can wipe the stored list. The impact is losing the tracking of an order. Nothing is exposed, and the key stays valid on the server. A well-formed finished or cancelled order with an old `placedAt` is also dropped by the 24 h rule, and `placedAt` comes from the customer's own clock. → **`public-site-docs`:** add one line to the `CLAUDE.md` Known limitations. (Optional hardening: require two replies that omit a pair before dropping it.)
- **The 2 s SSE retry for 500 and 502 has no limit.** It is the known "plain 2-second backoff" in `CLAUDE.md`. Exponential backoff is the planned fix.

## Unverified

- The `localStorage` merge between two real tabs.
- The 400, 404 and 503 stream paths against the real backend.
