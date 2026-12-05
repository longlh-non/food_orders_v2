---
task: staff-orders-feed-backend
status: passed
p0: 0
p1: 0
---

# Review: staff-orders-feed-backend (code-reviewer)

## Changed paths

- `backend/lib/staff_gate.dart`: `checkSessionOnly` and `isLiveSession`.
- `backend/lib/orders_api.dart`:
  - `GET /orders` and `/orders/stream` are now session only, checked before the hijack;
  - `_serveSse` gained `stillAllowed`, checked at each event and each ping, failing closed, with an idempotent `end()`;
  - the ping interval can be injected.
- Tests:
  - new: `backend/test/staff_orders_feed_test.dart` (21 tests) and `backend/test/staff_feed_helper.dart`;
  - 10 test files now sign in for `GET /orders` and the stream. Every changed test, with its reason, is listed in the implementation report.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `feed-backend-analyze.log` |
| `make backend-test` | 0 (+1109) | `feed-backend-test.log` |
| `make format-check` | 0 | `feed-format-check.log` |
| `make boundaries` | 0 | `feed-boundaries.log` |
| `make check` | 0 | `feed-check.log` |
| `make check` (final, after the P2-4 comment fix) | 0 | `feed-final-check.log` |

## Findings: P0 0, P1 0, P2 5

- **P2-1:** no test covers a `stillAllowed` that throws. **Deferred:** add a test that closes the database while a staff stream is open, then expects the stream to end. This goes to `order-abuse-limits-backend`, which edits the same file next.
- **P2-2 (and security P2-1):** every event and ping re-checks every staff stream, which costs a full `staff_sessions` select plus HMACs. There is also no cap on staff streams per session. Only a token holder can use this. **Deferred:** cache the "live until" time per connection, and add a staff stream cap if it ever matters.
- **P2-3 (and security P2-2):** after the server ends a stream, the socket's read side stays open until the client closes it. Proxies and browsers close on end of stream, so only a former token holder could keep it open. **Accepted.**
- **P2-4:** the stale "every 30s" comment. **Fixed.**
- **P2-5:** the `CLAUDE.md` "Contract ahead of code" note still says `GET /orders` and the stream are open. **Deferred to `public-site-docs`**, which removes the note and needs owner approval for `CLAUDE.md`.

## Deploy

From this card on, the restaurant app on this branch can't load orders until `order-privacy-restaurant-feed` ships. Release the backend and both apps together.

## Unverified

That a real tablet keeps its stream through a whole shift behind Caddy, and is dropped within 30 s of logout or expiry (owner acceptance).
