---
task: staff-login-restaurant
status: passed
p0: 0
p1: 0
---

# Security review: staff-login-restaurant

This was an independent first-pass review by the `security-reviewer`. It used the same candidate and gate results as `docs/reviews/execute-staff-login-restaurant.md`.

## Gates

| Command | Exit |
|---|---|
| `make format-check` | 0 |
| `make boundaries` | 0 |
| `make analyze` | 2 (only the local-SDK `material.dart` `deprecated_member_use` infos; see the execute report) |
| `make test` | 0 |
| `make backend-analyze` / `make backend-test` | 0 / 0 |
| `flutter build web` (restaurant, demo) | 0 / 0 |

## Findings (P0 0, P1 0, P2 2, both deferred)

- **P2-1: another tab's stale 401 or logout can delete this tab's newer stored session.**
  - Where: `staff_session_controller.dart` `endLocally` and `signOut`, and `staff_session_storage_web.dart`.
  - Path: two tabs share one `localStorage` key, and `_writeSession(null)` removes that key without checking which token it holds.
  - Impact: availability only. No token leaks and the lock is not affected.
  - Deferred as D3 in the execute report.
- **P2-2: the device-label field counts characters as the user sees them (graphemes), but the client counts UTF-16 units.**
  - Impact: a misleading "login failed" text. Nothing is sent, so the lock is not touched.
  - Deferred as D2.

## Checked and clean

- **The token is never exposed.** Every `toString` hides it, exception messages carry only the route and status, it never appears in a `Text`, a URL or a `debugPrint`, and it is sent to no route other than the session routes and logout.
- **Each route gets the right header.** The export sends only the password headers. Session routes send only `X-Staff-Session`. The login sends no session header.
- **No 401 loop can feed the 5-in-60-seconds lock.** Login and export are single-shot, and a 401 clears the password field.
- **A late 401 can't end a newer session.** `endLocally(token:)` checks which token the failed call used.
- **No double submit on login.** The busy flag is set before the await.
- **The plain-characters check runs before anything is sent.**
- **Typed values don't linger.** Fields are cleared and disposed, and the holder is gone.
- **Autofill is off on every new field.**
- **The gate never fails open in the app.** Signed out, there is no Navigator at all.
- **The demo is harmless.** Its root dialogs can outlive a sign-out, but they then send nothing.
- **The test hook is not in production.** `setInstanceForTest` is `@visibleForTesting` and has no production caller.
- **The accepted risks in CLAUDE.md are not weakened.**

## Unverified (owner acceptance)

- Whether Chrome or iOS Safari still offer to save the shared password.
- Logout in one tab does not end other tabs until their first 401.
- Everything on the card's real-device row.
