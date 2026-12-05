---
task: order-abuse-limits-backend
status: passed
p0: 0
p1: 0
---

# Review: order-abuse-limits-backend (code-reviewer)

## Gates (first candidate)

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `abuse-backend-analyze.log` |
| `make backend-test` | 0 (+1163) | `abuse-backend-test.log` |
| `make format-check` | 0 | `abuse-format-check.log` |
| `make boundaries` | 0 | `abuse-boundaries.log` |
| `make check` | 0 | `abuse-check.log` |

## Round 1 findings: P0 0, P1 1, P2 6

- **P1-1:** the body deadline answers **408**, which is not in the `CLAUDE.md` contract (neither the `POST /orders` row nor the check order). `CLAUDE.md` wins, and an edit needs owner approval. **Fix:** answer 400 with the fixed text "Request body took too long"; the contract already allows 400 for an invalid body.
- **P2-1:** if the second ceiling check ever refused, its 429 would already be counted. That can't happen today. Fix: take the attempt back, with a unit test.
- **P2-2 (also security P2-2):** `bucketFor` refreshes an entry's last activity even for a request refused with 429 or a stream connect. Requests that count nothing can then keep entries from being dropped, and a wide flood could push real customers into the overflow bucket. Fix: judge eviction only by counted attempts and taken stream slots.
- **P2-3:** the parallel HTTP test can't tell the reservation from the second check. Fix: assert that refused requests never listened to their body.
- **P2-4:** in Docker, every customer shares one bucket until `order-abuse-limits-deploy-config` ships. **Deferred:** they must reach Docker together, and they do, in the same release.
- **P2-5:** a production request whose peer address is unknown lands in a shared `unknown` bucket. **Deferred:** accepted and documented in `public-site-docs`.
- **P2-6:** the overflow bucket uses `DateTime.now()` instead of the injected clock. Fix it.

## Deferred to `public-site-docs` (needs owner approval for `CLAUDE.md`)

- The Known-limitations sentence "a request that stalls ... holds a slot until the connection ends" is out of date: a slot is now held for at most 10 s.
- `TRUSTED_PROXIES` treats CIDR ranges and `ip:port` as invalid.

## Re-review 1 (after fix round 1)

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `abuse-r1-backend-analyze.log` |
| `make backend-test` | 0 (+1166) | `abuse-r1-backend-test.log` |
| `make format-check` | 0 | `abuse-r1-format-check.log` |
| `make boundaries` | 0 | `abuse-r1-boundaries.log` |
| `make check` | 0 | `abuse-r1-check.log` |
| `make check` (final, after the two P2 polish fixes below) | 0 | `abuse-final-check.log` |

**Round 1 status:** P1-1 and P2-1, P2-2, P2-3 and P2-6 are fixed, and each fix has a test.

- **P1-1:** a slow body now gets 400 "Request body took too long".
- **P2-2:** only a counted attempt or an opened stream makes an address-table entry live.

The design with detached buckets adds no new bug. A lookup and its activity always happen in one synchronous step, so concurrent requests from one new address share a single bucket. An entry with an open stream is never dropped, the overflow bucket never joins the table, and memory stays bounded.

**New findings: P0 0, P1 0, P2 3.**

- **P2-A:** a test that injects a `window` shorter than `bodyReadTimeout` could make a bucket re-join the table. **Fixed:** a doc comment on `OrderLimits.window`. It can't be an assert, because the constructor is `const`.
- **P2-B:** the test called "overflow bucket uses the injected clock" didn't check the clock. **Fixed:** renamed to "the overflow bucket never joins the table".
- **P2-C:** `uncountAttempt` keeps the entry fresh. That path can't be reached today. **Accepted.**

**Still deferred:**

- **P2-4:** in Docker, every customer shares one bucket until `order-abuse-limits-deploy-config` ships; both go out in the same release.
- **P2-5:** an unknown peer address joins the shared `unknown` bucket.
- **`CLAUDE.md` text for `public-site-docs`** (needs owner approval): the Known-limitations sentence "holds a slot until the connection ends" (it is now at most 10 s), and which `TRUSTED_PROXIES` formats are valid.
