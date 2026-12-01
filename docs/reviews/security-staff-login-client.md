---
task: staff-login-client
status: passed
p0: 0
p1: 0
---

# Security review: staff-login-client

Reviewer: security-reviewer (the card has `securityReview: required`: new staff session **token storage** in the restaurant Flutter app). Read-only; gates were run by the main session (see `execute-staff-login-client.md`). **P0 0, P1 0, P2 1 → fixed.**

## Context noted by the reviewer

This diff is additive/not-yet-wired-in from the running app's point of view: no production call site (`main.dart`, `orders_page.dart`, `menu_admin_state.dart`) was changed to actually *use* `StaffSessionController` yet — they still use `StaffCredentialsHolder`. That wiring, and the UI, come in `staff-login-restaurant`. So the trust-boundary surface this review covers is: a hostile/tampered `POST /staff/login` or `/staff/logout` response (plain-HTTP LAN MITM is an already-accepted, pre-existing risk — see CLAUDE.md), a corrupted/tampered `localStorage` value, and the staff-typed `deviceLabel`.

## P2 (found and fixed) — the stored token's shape was never validated

`StaffSession.tryFromJson` accepted any non-empty string as `token`, with no character-shape check, then put it verbatim into the `X-Staff-Session` header via `headers`. By contrast, `StaffCredentials.isSendable` explicitly restricts the staff ID and password to printable ASCII specifically to keep control characters out of headers. If a hostile/MITM'd login response (or a corrupted `localStorage` entry) carried a token containing e.g. `\r\n`, it would have flowed unchecked into a header on every later staff call.

**Not exploitable in practice today:** an attacker able to forge the login response in-flight already has far more direct options (forging orders, menu data, etc.), and both `dart:io`/browser `fetch`/`XMLHttpRequest` validate header values and throw rather than permit request-splitting. Still fixed for defense-in-depth and consistency with `StaffCredentials.isSendable`'s existing rule.

**Fix:** `StaffSession.tryFromJson` now requires the token to match the server's own token shape (`^[A-Za-z0-9_-]{43}$`, 43 characters of base64url — confirmed against `backend/test/staff_login_test.dart`'s own pin on the real format), rejecting (and, via the storage-layer fix below, deleting) anything else as malformed. Two new test cases cover this (`'a token with the wrong shape (too short)'`, `'a token with a character base64url never has'`).

## Checked and clean

1. **Token exposure.** No `print`/log call anywhere in the new files. `StaffSession.toString()` and `StaffSessionController.toString()` are both overridden to hide the token, both tested. Every `StaffSessionException` builds a fixed message string, never interpolating the token, id, password or raw server body — verified against a test where the fake server response body deliberately echoes the token.
2. **Storage correctness.** `staff_session_storage_web.dart` wraps every `localStorage` call and `jsonDecode`/`tryFromJson` call so a blocked/full/throwing storage API or malformed JSON degrades to "nothing stored," never an uncaught exception. (Also now actively deletes a malformed value — see the code-reviewer's companion P2, fixed alongside this one.) The key is a fixed string scoped by the browser's native per-origin `localStorage` isolation; no cross-origin read/write path is introduced.
3. **`init()`'s phone-clock expiry check is a client-side convenience only**, not a trust decision: a forged `expiresAt` can only make the client believe a dead session is alive locally, and no production code in this card's scope treats `signedIn` as a security decision — every real staff action still goes to the server (the actual trust boundary), and this card wires nothing up yet.
4. **`logout()`'s blanket error-swallowing** (never throws, on any status or network error) cannot be exploited as a security bypass: the device-local sign-out (clearing memory+storage, notifying) happens synchronously *before* the best-effort server call, and nothing anywhere reads the logout call's outcome to make a decision.
5. **`MenuAdminClient`'s new `staffHeaders` parameter**: every call site still builds headers only from an already-`isSendable`-checked `StaffCredentials.headers`; nothing bypasses that check to let an unvalidated value reach the HTTP layer.
6. **No new dependency**: `pubspec.yaml`/`pubspec.lock` unchanged by this diff; `http`/`web` were already present.
7. **Import boundaries**: no new file imports `lib/shared/` or `lib/customer/`; grepped both directories for any reference to the new staff-session symbols — none found.

## Deferred

None — the one P2 was fixed in this round.

## Needs real-environment confirmation (owner acceptance)

That `localStorage` actually persists the session across a real Chrome reload and is gone after logout (the card's own acceptance line) — not checkable here.
