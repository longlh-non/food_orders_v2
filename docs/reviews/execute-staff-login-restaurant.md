---
task: staff-login-restaurant
status: passed
p0: 0
p1: 0
---

# Review: staff-login-restaurant

The restaurant app now sits behind a staff login screen. Every staff action uses the session, and the export still asks for the password every time.

## What changed

**New screens and helpers**
- Login screen: `lib/restaurant/pages/staff_login_page.dart`.
- Gate: `lib/restaurant/widgets/staff_login_gate.dart`. It is used in `MaterialApp.builder` in `lib/restaurant/main.dart`, so ending the session removes the whole Navigator, including the menu editor and any open dialogs.
- Staff-action helper: `lib/restaurant/pages/staff_action.dart` (`runStaffAction`). A 401 runs `endLocally(token:)` and the call is never retried.

**Moved onto the session**
- The orders page: status change, confirm payment, switch to cash. It also gets a logout button.
- `MenuAdminState` and `MenuEditPage`:
  - A 401 ends the session.
  - `MenuSaveResult.needsCredentials` is now `sessionEnded`.
  - `MenuSaveError.wrongCredentials` is removed.

**Export dialog**
- Both fields are empty every time it opens.
- It shows the `exportPasswordNote` line.
- A 401 clears only the password field and never touches the session.
- It never sends `X-Staff-Session`.

**Controller additions**
- `login()`.
- `sessionEnded`, which drives the `staffSessionEnded` note.
- `endLocally({token})`, so a late 401 never ends a newer session.
- `setInstanceForTest` (marked `@visibleForTesting`).

**Removed:** `StaffCredentialsHolder` and `lib/restaurant/widgets/staff_login_dialog.dart`.

**Demo decision (recorded as the card asks):** `lib/dev/demo.dart` puts its restaurant half behind the same gate, with its own Navigator. Dialogs there still open over the whole window, as noted in the comment.

**Tests**
- New: `test/staff_login_test.dart` (28 tests) and `test/helpers/staff_session.dart`.
- New controller tests in `test/staff_session_controller_test.dart`.
- Updated: `orders_page_test`, `menu_edit_page_test`, `menu_add_form_test`, `menu_admin_state_test`, `export_month_test`, `restaurant_l10n_test`, `staff_credentials_test`, `widget_test`.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | Only 32 `deprecated_member_use` infos on `package:flutter/material.dart`. They come from the local Flutter 3.50.1; CI pins 3.47.7. It is the same kind of info as the recorded baseline of 30: this diff deletes one file that had it and adds three. No other analyzer output. **Not a pass by the contract: it is pending CI on 3.47.7.** |
| `make test` | 0 | 881 tests |
| `make backend-analyze` | 0 | No backend change |
| `make backend-test` | 0 | 1010 tests |
| `make check` (final candidate) | 2 | Stops at `analyze`, for the reason above. The other five targets were each run separately on the same candidate and exited 0 (rows above). |
| `flutter build web -t lib/restaurant/main.dart` | 0 | |
| `flutter build web -t lib/dev/demo.dart` | 0 | |

## Round 1: code-reviewer (P0 0, P1 0, P2 6)

The reviewer checked every Goal item and every listed test and found them all present. Other checks:
- No credential prompt remains outside the login screen and the export dialog.
- The token never shows on screen or in a captured debug print.
- No 401 loops.
- Every controller and listener is disposed, and `mounted` is checked after awaits.
- The gate removes pushed routes and dialogs.

The six P2 findings are deferred (see "Deferred follow-ups" below):
1. Snackbars carry over to the login screen. `MaterialApp`'s `ScaffoldMessenger` sits above `builder`.
2. Orders that arrive while staff are on the login screen never chime. This follows from the card's "starts fresh" design.
3. The device-label field counts characters as the user sees them (graphemes), but the limit is 40 UTF-16 units. A label that is too long, or one with a pasted control character, therefore shows the generic "login failed" text. Nothing is sent and the lock is not touched.
4. Status-change 403/429/409 now show the `payDisabled`/`payTryLater`/`payConflict` texts, and 409 also re-reads the list. Before, every failure showed `orderUpdateFailed`. This was a deliberate choice: the old single text could not tell staff to wait or that the order had moved on. Other failures keep `orderUpdateFailed`.
5. Docs outside this card's scope are stale. CLAUDE.md "Staff confirm" still says the app asks for the ID and password, and "Staff session" says the login screen comes in later tasks. `docs/runbook-local.md` probably needs the same update. Editing CLAUDE.md needs owner approval.
6. `make analyze` did not exit 0 locally (see Gates).

## Security review

See `docs/reviews/security-staff-login-restaurant.md`: P0 0, P1 0, P2 2.

## Deferred follow-ups (P2)

- **D1 (code P2-1):** clear snackbars when the gate switches to signed out, or give the signed-in child its own `ScaffoldMessenger`. Add a test.
- **D2 (code P2-3, security P2-2):** check the device label's UTF-16 length and control characters before sending, and show a specific message for it.
- **D3 (security P2-1):** when clearing, remove the stored session only if it still holds the token being ended. Today a stale tab's 401 or logout can delete the newer session another tab stored on the same origin. That costs availability only.
- **D4 (code P2-2):** document that a cash order that arrives while staff are on the login screen does not ring, either in CLAUDE.md "Notifications" (owner approval needed) or in a follow-up.
- **D5 (code P2-5):** a docs pass on CLAUDE.md "Payment by bank transfer → Staff confirm", "Staff session" and `docs/runbook-local.md`. This fits the existing `staff-login-docs` card.
- **D6 (code P2-4):** optionally rename the `pay*` failure keys to neutral names. That is an ARB change, so it belongs to a shared-scope card.
- **D7 (code P2-6):** confirm in CI on Flutter 3.47.7 that `make analyze` exits 0.

## Unverified (owner acceptance)

- Login, reload, the 16-hour expiry, logout on two devices at once, and the export password prompt on the real tablet and phone.
- Whether browsers offer to save the shared password despite `autofillHints: []`.
- That logout in one tab doesn't sign out other open tabs until their first 401.

## Note

`docs/deploy.md` still has the owner's unrelated uncommitted edit, untouched by this diff. The deleted `lib/restaurant/widgets/staff_login_dialog.dart` was removed with `git rm`, so the deletion is staged. Nothing was committed.
