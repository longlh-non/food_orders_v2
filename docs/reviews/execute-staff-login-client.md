---
task: staff-login-client
status: passed
p0: 0
p1: 0
---

# Review: staff-login-client

Flutter, restaurant-app-only (`lib/restaurant/`), no `lib/shared/` or `lib/customer/` changes (invariant 2). New: `lib/restaurant/api/staff_session_client.dart` (`StaffSession`, `StaffSessionFailure`, `StaffSessionException`, `StaffSessionClient`), `lib/restaurant/state/staff_session_controller.dart` (`StaffSessionController extends ChangeNotifier`), `lib/restaurant/state/staff_session_storage.dart` + `_web.dart` + `_stub.dart` (conditional-export `localStorage` persistence, key `food_orders_staff_session`, mirroring `lib/shared/locale_storage*.dart`), `test/staff_session_client_test.dart`, `test/staff_session_controller_test.dart`. Modified: `lib/restaurant/api/menu_admin_client.dart` (`updateItem`/`addItem` now take `Map<String, String> staffHeaders` instead of `StaffCredentials`; the `isSendable` `ArgumentError` check moved up into `lib/restaurant/state/menu_admin_state.dart`'s `_save`/`addItem`, matching the precedent already set by `orders_page.dart`), `lib/restaurant/api/export_client.dart` (doc-comment only: a session is never enough for the export), `lib/restaurant/state/staff_credentials.dart` (doc-comment-only deprecation note on `StaffCredentialsHolder`, no `@Deprecated` annotation — its two live call sites are untouched and move in `staff-login-restaurant`), `test/menu_admin_client_test.dart` / `test/menu_admin_state_test.dart` (updated/moved coverage for the signature change). No new dependency (`http`/`web` already present); backend, screens, ARB strings and `lib/shared/` untouched, per the card's non-goals.

## Gates

| Command | Exit | Note |
|---|---|---|
| `flutter analyze --fatal-infos` | 2 → 0 new | exactly the pre-existing 30-info `deprecated_member_use` baseline both before and after the fix round; 0 issues from this diff (two real `undefined_method` errors and one `use_null_aware_elements` info were introduced and fixed mid-round — see Round 1 code-reviewer notes) |
| `flutter test` | 0 | 811 (first pass) → 814 after the fix round (3 new tests) |
| `make boundaries` | 0 | confirmed by eye too: no new file imports `lib/shared/` or `lib/customer/` |
| `dart format --output=none --set-exit-if-changed` on every touched file | 0 | run per-file, not whole-repo `make format-check` |
| `flutter build web -t lib/restaurant/main.dart` | 0 | compiles the web-only `staff_session_storage_web.dart` (`package:web`); re-run after the fix round, still 0 |
| `make check` | 2 | stops at `make analyze` on the pre-existing 30-info baseline (same as above); the other five targets in the chain (`format-check`, `boundaries`, `test`, `backend-analyze`, `backend-test`) were each re-run individually and recorded here: `make format-check` (whole repo, 139 files, 0 changed) exit 0, `make boundaries` exit 0, `make test` exit 0 (814), `make backend-analyze` exit 0, `make backend-test` exit 0 (945) — backend is untouched by this card and unaffected |

(An intermediate `make analyze` run, before the two `menu_admin_client.dart`/`staff_session_client.dart` self-review fixes below, caught two `undefined_method` errors from dropping the `staff_credentials.dart` import that held `retryAfterSeconds`, and one `use_null_aware_elements` info; both fixed before freezing the candidate for review, so the frozen candidate's gates above are already clean.)

## code-reviewer: P0 0, P1 0, P2 2 → fixed

Traced every required test against `staff_session_client_test.dart`/`staff_session_controller_test.dart` and found them all present and correctly exercising what they claim: login request shape, every status-code mapping including malformed-reply rejection for 7 distinct bad shapes, `ArgumentError` validation order (credentials before device label) with nothing sent, token-never-leaks (including against a reply body that echoes the token), logout's best-effort swallowing of both a 401 and a network error specifically, and the controller's `signIn`/`signOut`/`endLocally`/`init` semantics including notify-exactly-once, clear-before-the-async-server-call ordering (proven via a flag set inside the mock handler, not just end state), the two-controller-instances-share-storage "reload" test, and the export/controller decoupling test. The `menu_admin_client.dart`/`menu_admin_state.dart` relocation preserves the exact pre-existing observable outcome for unsendable stored credentials (`ArgumentError` → generic `on Object` catch → `MenuSaveError.other`), confirmed by reading the full catch chain and the two new state-level tests; no path lets an unchecked `StaffCredentials` reach the HTTP layer. Import boundaries clean by eye, matching `make boundaries`.

Findings (both fixed in this round, no re-review needed — neither was P0/P1):
- **P2** — `staff_session_storage_web.dart` only actively deleted an expired-but-well-formed stored session, never an unreadable/malformed one, a minor deviation from the card's "is deleted" wording for all three cases grouped together. **Fixed:** `readStoredStaffSession()` now calls `writeStoredStaffSession(null)` whenever the raw value fails to parse or `StaffSession.tryFromJson` rejects its shape, same as the controller already did for an expired one. (Web-only code; verified by the `flutter build web` compile check, not by a VM test — consistent with the card's own note that "the web storage implementation is not run by `flutter test`.")
- **P2** — `signOut()` had no no-op guard for an already-signed-out controller (unlike `endLocally()`, which has one and is tested for it), so a redundant call still wrote to storage and notified. **Fixed:** added the same `if (previous == null) return;` guard; added a test ("a second call on an already-signed-out controller does nothing") mirroring `endLocally`'s existing one.

Also noted, not a finding: `lib/restaurant/main.dart` doesn't yet call `StaffSessionController.instance.init()` — correct per this card's explicit "No screens in this card" / non-goals; flagged for `staff-login-restaurant` (the card that wires callers) to double-check it adds that call.

## Security review: see `security-staff-login-client.md`.

## Deferred (written down)

None — the one P2 security finding and the two P2 code-review findings were all fixed in this same round; see above and the security report.

## Unverified (owner acceptance)

The session really persisting across a real Chrome reload and being gone after logout (the card's own acceptance line) — not checkable from this session; `flutter build web` only proves it compiles. iOS Safari / general browser `localStorage` behavior: out of scope here, already tracked elsewhere in the project as unverified.
