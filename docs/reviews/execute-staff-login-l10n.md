---
task: staff-login-l10n
status: passed
p0: 0
p1: 0
---

# Review: staff-login-l10n

Shared-scope (`lib/shared/l10n/**` + one new test), no `securityReview` trigger (pure l10n data and generated code, no network/HTTP/CORS surface).

Added 9 new keys (`staffLoginButton`, `staffLoginBusy`, `staffDeviceLabelLabel`, `staffDeviceLabelHint`, `staffLoginDisabled`, `staffLoginFailed`, `staffLogout`, `staffSessionEnded`, `exportPasswordNote`) to all 10 `lib/shared/l10n/app_*.arb` files; `app_vi.arb` is the owner-facing draft with `@key` metadata, the other 9 are machine-quality drafts. Deliberately reused existing keys rather than duplicating: `staffLoginTitle`, `staffIdLabel`, `staffPasswordLabel`, `staffWrongCredentials`, `tooManyTriesLater`, `tooManyTriesWait` (the card's suggested `staffLoginHeading` was dropped in favor of the already-existing `staffLoginTitle`, which already says "Đăng nhập nhân viên"). Ran `flutter pub get` to regenerate `lib/shared/l10n/app_localizations*.dart` (checked in per convention). Updated `lib/shared/l10n/README.md` with the new section, matching the format of the prior feature sections. Added `test/shared/staff_login_l10n_test.dart`, the one small test the card specifies.

No screen uses any of these keys yet — that's `staff-login-restaurant`, a separate later card.

## Gates

| Command | Exit | Note |
|---|---|---|
| `flutter pub get` | 0 | regenerated `app_localizations*.dart` from the updated ARBs |
| `flutter analyze --fatal-infos` | 2 → 0 new | exactly the pre-existing 30-info `deprecated_member_use` baseline, unchanged |
| `flutter test` | 0 | 845 tests (up from 844, the +1 being the new test file); includes `arb_completeness_test.dart` unchanged and passing |
| `dart format --output=none --set-exit-if-changed lib test backend` | 0 | 0 changed |
| `make boundaries` | 0 | |

## Round 1 — code-reviewer: P0 0, P1 0, P2 0

Verified independently: all 10 ARB files have the exact same key set, no omitted/reordered/duplicated keys; no copy-paste/mismatched key-value pairs across the 10 languages for the 9 new keys; the reuse-vs-new-key decisions are correct against the actual `app_vi.arb` content; the new test matches the card's requirement verbatim; the README section matches the established format; no invariant violations (diff confined to `lib/shared/` + `test/shared/`, no new dependency); the generated `app_localizations*.dart` files are properly in sync with no stale or hand-edited content. Approved with no findings.

## Deferred

None.

## Note to the owner (out of scope for this task)

`docs/deploy.md` still carries the pre-existing, unrelated uncommitted edit noted in earlier cards this session; confirmed again as untouched by this diff.

## Unverified (owner acceptance)

Wording of 9 of the 10 languages (`vi` pending acceptance, `en` drafted, the 8 machine-translated languages unverified) — per the card and CLAUDE.md's established LANG5 policy, this is owner acceptance, not something an agent can check.
