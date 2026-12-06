---
executor: task-executor
scopes: [restaurant, dev-infra]
workKinds: [flutter, quality-gate]
blockedBy: [order-privacy-shared-client]
securityReview: required
---

# Restaurant: start the order list and live stream with the staff session

Planned 2026-12-04. Contract in `public-site-contract` (PS-10, PS-11). After `staff-orders-feed-backend` the list and the stream answer 401 without `X-Staff-Session`; this card makes the restaurant app send it and react to its end. Security review required: the staff token on two more requests.

## Sources

`lib/restaurant/main.dart` (`OrderRepository.instance.init()` before `runApp`, today and as left by `order-privacy-shared-client`), `lib/restaurant/state/staff_session_controller.dart` (`headers`, `signedIn`, `endLocally(token:)`, `signOut`), `lib/restaurant/widgets/staff_login_gate.dart`, `lib/restaurant/pages/orders_page.dart` (`initState` seeds `_seenIds` from the orders already loaded; `_onRepoChanged` rings for unseen ids; `refresh()` use), `lib/shared/api/order_repository.dart` (`start`, `stop`, `onUnauthorized`), `lib/dev/demo.dart`, existing restaurant tests.

## Goal

1. A small binding in `lib/restaurant/` (a function or a few lines in `main.dart`, no new class unless needed): listens to `StaffSessionController.instance`; when signed in, calls `OrderRepository.instance.start(staffHeaders: headers, onUnauthorized: () => controller.endLocally(token: <the token that was used>))`; when signed out, calls `stop()` (the cache is cleared, so a signed-out device holds no orders). A new sign-in with a new token restarts the feed.
2. **No chime storm:** the orders that arrive in the **first load after a (re)start** of the feed must not ring, exactly like "orders already loaded when the page opens don't ring" today. Today `OrdersPage.initState` seeds from what is already in the cache, but after this change the page is built after sign-in while the cache is still empty. Fix it in the smallest way (e.g. the repository marks the first load and the page seeds from it), and test it.
3. Every other place that triggers a list read (the page's `refresh()`) goes through the running feed's headers; a 401 there also ends the session locally.
4. `lib/dev/demo.dart`: the right pane behaves the same (signs in, then shows orders).
5. The token is never logged, shown or put in an error.

## Non-goals

Backend, customer code, changes to the login screen, the export (keeps the password).

## Tests written with the change

- Signed in at start -> `GET /orders` and the stream carry `X-Staff-Session`; signed out -> no order request at all.
- A 401 on the list or the stream -> back to the login screen with "session ended"; a late 401 for an old token does not end a newer session.
- Sign out -> cache cleared, stream cancelled (no leaked subscription); sign in again -> one new feed.
- Signing in with 3 `preparing` orders on the server rings **zero** times; a new order after that rings once.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check`, `make boundaries` exit 0 |
| No token leak; no subscription leak; no request without a session | `security-reviewer`, `code-reviewer` (reviews) |
| A real tablet: login shows orders live, the chime rings for new orders only, logout empties the screen, a 16 h expiry returns to the login | owner acceptance, "unverified" until done |

## Follow-ups from the `order-privacy-shared-client` review (2026-12-05)

Do these in this card:

- **Sign-out:** any sign-out, explicit or 401, must call `OrderRepository.instance.stop()`. That closes the stream and clears the cached list, so a signed-out tablet keeps no customer names in memory (security P2-1). Add a test for both cases.
- **A stream 403:** it currently leaves `running` true, so `start` with the same headers can't restart the feed (code P2-1). End the feed on a 403 without calling `onUnauthorized`, and test that a second `start` reconnects.
- **Generation races (code P2-2):** add tests for `stop()` and for `start(other headers)` while the first `GET /orders` is still pending, and for a late 401 from an old generation.
- **Shared start code (code P2-5):** remove the duplicated temporary `_startOrderFeed` in `lib/restaurant/main.dart` and `lib/dev/demo.dart`. `lib/dev` may reuse the restaurant's code.
