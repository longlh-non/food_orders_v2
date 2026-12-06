---
task: order-privacy-restaurant-feed
status: passed
p0: 0
p1: 0
---

# Security review: order-privacy-restaurant-feed

Gates: see `docs/reviews/execute-order-privacy-restaurant-feed.md`.

## Result: P0 0, P1 0, P2 3, all deferred

Checked and clean:
- The token never reaches a log, an error, the UI or a URL.
- Every end of a session clears the cache and the stream: explicit sign-out, a 401 on the list, the stream or a refresh, and the expiry found at start.
- A late 401 for an old token can't end a newer session (generation guard plus `endLocally(token:)`).
- No order read or stream opens without a session.
- No retry storm after a 401 or 403.
- The chime counter can't be changed by a hostile stream event.
- The boundaries hold.

## Deferred

- **P2-1:** a staff write that is in flight when staff sign out (`updateStatus`, `confirmPayment`, `staffSwitchToCash`) can merge its reply into the cache after `stop()` has cleared it. The name stays in memory only, behind the login gate. **Fix:** capture `_generation` before the await and skip `_merge` if it changed; still rethrow errors.
- **P2-2:** the 16-hour expiry is noticed only at the next connect, refresh or staff action. There is no timer. A tablet left open with the screen unlocked keeps showing names past the session's life. **Fix:** one timer at `expiresAt` that calls `endLocally(token:)`, or a check when the page becomes visible. The "convenience gate" stance is already documented.
- **P2-3:** after a stream 403, the feed ends but the cache stays and nothing is shown. **Fix:** treat it like a 401 (clear), or call `stop()` and show a message.

## Unverified

- Whether the server closes an already-open staff stream on expiry.
- Whether `SnackBar`s showing a customer name are still visible right after sign-out (the login gate probably covers the whole Scaffold).
