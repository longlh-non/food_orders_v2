---
task: order-key-backend
status: passed
p0: 0
p1: 0
---

# Review: order-key-backend (code-reviewer)

## Changed paths

- New: `backend/lib/order_keys.dart`, which holds key generation, the format check, `hashOrderKey`, header parsing and `CustomerStreamSlots`.
- `backend/lib/database.dart`: schema step 13 (`customer_key_hash` plus a unique index).
- `backend/lib/orders_api.dart`:
  - the key on `POST /orders`: the reply is a copy, with `no-store`;
  - `_keyOpens`, checked first on `switch-to-cash`, `renew-payment` and `payment-qr`;
  - `GET /my-orders`;
  - `GET /my-orders/stream` with its caps;
  - a shared `_serveSse` helper.
- Tests:
  - new: `backend/test/order_key_test.dart` (46 tests) and `backend/test/customer_keys_helper.dart`;
  - mechanical updates in existing tests: schema version 13, the rewind tests drop step 13, positional INSERTs get one more NULL, POST replies are compared without `customerKey`, and the customer routes send the key.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each one ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `okey-backend-analyze.log` |
| `make backend-test` | 0 (+1088) | `okey-backend-test.log` |
| `make format-check` | 0 | `okey-format-check.log` |
| `make boundaries` | 0 | `okey-boundaries.log` |
| `make check` | 0 | `okey-check.log` |

The executor also broke the code on purpose in four places: removing the stream filter, moving the key check after the lazy expiry, putting the key into the published map, and never releasing a slot. The tests caught each break, and the code was then restored byte for byte.

## Findings: P0 0, P1 0, P2 5, all deferred

- **P2-1 (also security P2-2):** a phone that vanishes without closing the socket keeps its stream slot until TCP gives up. The app falls back to polling. Optional fix: also release on `channel.sink.done`, or add a write timeout.
- **P2-2:** if the asynchronous `detachSocket` fails after the hijack, one slot can leak until a restart. Very unlikely. Fix: document it, or add a watchdog.
- **P2-3:** `OrdersApi.close()` neither ends customer streams nor releases their slots. `/orders/stream` already behaves the same way, and `close()` only runs on SIGINT.
- **P2-4:** `/orders/stream` is still registered after the `/orders/<id>/...` routes. That is harmless, because no `GET /orders/<id>` route exists, and the code comment says so. The card's wording is replaced by that comment.
- **P2-5: deploy order.** Today's customer app sends no `X-Order-Key`. **Do not deploy this backend before the `order-privacy-*` client cards ship**, or the payment page gets 404. The whole public-site work goes out as one release (see the `CLAUDE.md` "Contract ahead of code" note).

The earlier optional follow-up (P2-C of the contract review: count only orders that haven't ended toward the stream match) stays deferred. It goes with the stream-exhaustion text in `public-site-docs`.
