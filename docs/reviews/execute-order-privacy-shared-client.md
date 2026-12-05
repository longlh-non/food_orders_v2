---
task: order-privacy-shared-client
status: passed
p0: 0
p1: 0
---

# Review: order-privacy-shared-client (code-reviewer)

## Changed paths

- `lib/shared/api/order_api_client.dart`:
  - `PlacedOrder`, `fetchMyOrders`, `streamMyOrders`, `StreamRefusedException`;
  - staff headers on `fetchOrders` and `streamUpdates`;
  - abortable SSE: a `StreamController` plus `http.AbortableRequest`;
  - `retryDelay`.
- `lib/shared/api/order_repository.dart`:
  - `start`, `stop` and `running` replace `init`;
  - a generation counter;
  - 401 → `onUnauthorized`;
  - the temporary customer-key stopgap.
- `lib/customer/main.dart`, `lib/restaurant/main.dart` and `lib/dev/demo.dart`: the smallest working call sites (temporary).
- `CLAUDE.md`: one line. A customer stream **400** is now handled like a 503 (stop and poll). The owner approved this edit for this card on 2026-12-05.
- Tests:
  - new: `test/shared/order_privacy_client_test.dart` (38 tests);
  - about 10 existing tests adapted, with the reason for each in the implementation report. None lost an assertion.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make analyze` | 0 | `psc-analyze.log` |
| `make test` | 0 (+1059) | `psc-test.log` |
| `make format-check` | 0 | `psc-format-check.log` |
| `make boundaries` | 0 | `psc-boundaries.log` |
| `make check` | 0 | `psc-check.log` |
| `make check` (final, after the P2-3 fix) | 0 (+1059, backend +1166) | `psc-final-check.log` |

The first round of reviews was cut off by a usage limit. It was re-run on the same frozen candidate.

## Findings: P0 0, P1 0, P2 7

- **P2-1:** a stream 403 leaves `running` true, so `start` with the same headers can't restart the feed. **Deferred** to `order-privacy-restaurant-feed`, which rewires start and stop.
- **P2-2:** the generation-counter races have no test. **Deferred** to `order-privacy-restaurant-feed`.
- **P2-3:** `start` passed the caller's map instead of the stored copy. **Fixed:** both calls now use the stored, unmodifiable copy.
- **P2-4:** the SSE controller ignores pause and resume. No caller pauses today. **Accepted.**
- **P2-5:** `_startOrderFeed` is duplicated in `lib/restaurant/main.dart` and `lib/dev/demo.dart`. It is temporary. **Deferred** to `order-privacy-restaurant-feed`.
- **P2-6:** `_customerKeys` has no limit and is never cleared. It is memory only. **Deferred:** `order-privacy-customer-pages` replaces it.
- **P2-7:** `CLAUDE.md` line 340 still names only `streamUpdates`, not `streamMyOrders`. **Deferred** to the customer card's `CLAUDE.md` edit, which needs owner approval, or to `public-site-docs`.

## Temporary state: must not ship on its own

These may only be released together with `order-privacy-restaurant-feed` and `order-privacy-customer-pages`.

- **Restaurant:**
  - the feed starts only from a session restored at startup, so after a fresh sign-in the list is empty until a reload;
  - signing out doesn't stop the feed;
  - after a 401 the cached orders stay in memory, behind the login gate.
- **Customer:**
  - no live updates;
  - keys are kept in memory per tab;
  - `PaymentClient.paymentQr` sends no `X-Order-Key`, so the old `bank_transfer` QR page gets 404. New orders can't use that flow; it is suspended.

## Unverified

That cancelling a stream really closes the browser's `fetch` and frees the server's stream slot through Caddy.
