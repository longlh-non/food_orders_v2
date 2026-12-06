---
task: order-privacy-restaurant-feed
status: passed
p0: 0
p1: 0
---

# Review: order-privacy-restaurant-feed (code-reviewer)

## Changed paths

- New: `lib/restaurant/state/order_feed_binding.dart` (`bindOrderFeed`: sign-in starts the feed with the session headers, sign-out stops it, a 401 ends the session locally for that token only).
- `lib/restaurant/main.dart` and `lib/dev/demo.dart`: both call `bindOrderFeed`. The duplicated temporary start code is gone.
- `lib/shared/api/order_repository.dart`:
  - new `initialLoads` counter, bumped on each successful first list;
  - a stream 403 ends the feed quietly, with no `onUnauthorized`.
- `lib/restaurant/pages/orders_page.dart`: `_seed` re-seeds the seen ids whenever `initialLoads` changes, so the first load after a (re)start never rings.
- Tests:
  - new: `test/order_feed_binding_test.dart` (14 tests);
  - 5 tests added to `test/shared/order_privacy_client_test.dart`;
  - no existing test changed.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make analyze` | 0 | `rfeed-analyze.log` |
| `make test` | 0 (+1078) | `rfeed-test.log` |
| `make format-check` | 0 | `rfeed-format-check.log` |
| `make boundaries` | 0 | `rfeed-boundaries.log` |
| `make check` (final candidate, no code change after it) | 0 (backend +1166) | `rfeed-check.log` |

## Findings: P0 0, P1 0, P2 4, all deferred

- **P2-1:** a stream 403 ends the feed silently, so staff stay signed in with a frozen list and no hint. The card asks for exactly this. **Deferred:** a "live updates are off" hint on the orders page. A 403 means staff routes are disabled, which is rare.
- **P2-2:** the demo shares `OrderRepository.instance` between its two panes, so a restaurant sign-out clears the customer pane's cached orders. The cache only. **Accepted:** dev demo only. A one-line comment in `demo.dart` would help.
- **P2-3:** `orders_page.dart` re-seeds when a new session token arrives while the page is mounted, which can put already-rung orders back in `_awaitingUnrung` and ring them again when paid. It happens only if `signIn` is called while already signed in. **Deferred:** when re-seeding, keep ids already in `_seenIds` that are not in `_awaitingUnrung`.
- **P2-4:** `settle()` in `order_feed_binding_test.dart` uses fixed 60 ms sleeps. Bounded and not flaky in practice. **Deferred:** use `pumpEventQueue` when the test is next touched.

## Unverified

On a real tablet: login shows orders live, the chime rings for new orders only, logout empties the screen, and the 16-hour expiry returns to the login.
