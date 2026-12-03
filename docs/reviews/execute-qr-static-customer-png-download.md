---
task: qr-static-customer-png-download
status: passed
p0: 0
p1: 0
---

# Review: qr-static-customer-png-download

Flutter, customer-app-only (`lib/customer/`), nothing in `lib/shared/` (invariant 2). Independent of the backend and of any screen — this card builds the download *utility* only; the button/page that will call it is a separate, later card (`qr-static-customer-payment-page`).

New files: `lib/customer/download/image_download_rules.dart` (pure: `isSameOriginImagePath`, `mimeForFileName`), `lib/customer/download/image_download_logic.dart` (the orchestration, `package:web`-free so it's VM-testable via injectable `fetch`/`save`), `lib/customer/download/image_download_web.dart` (the real browser Blob-and-link download, same pattern as the already-shipped `lib/restaurant/download/save_file_web.dart`), `lib/customer/download/image_download_stub.dart` (VM fallback — always `false`, never throws, per the card's explicit spec, deliberately unlike the restaurant's throwing stub), `lib/customer/download/image_download.dart` (the conditional-export barrel). Tests: `test/image_download_rules_test.dart`, `test/image_download_logic_test.dart`, `test/image_download_test.dart`.

## Gates

| Command | Exit | Note |
|---|---|---|
| `flutter analyze --fatal-infos` | 2 → 0 new | exactly the pre-existing 30-info baseline both before and after the fix round; one new `dangling_library_doc_comments` info was caught and fixed mid-development (added a `library;` directive) |
| `flutter test` | 0 | 844 tests (up from 841 after the first pass, 814 before the card) |
| `dart format --output=none --set-exit-if-changed` on every touched file | 0 | |
| `make boundaries` | 0 | confirmed nothing in `lib/shared/` imports `customer/download/*` |
| `flutter build web -t lib/customer/main.dart` | 0 | compiles the web-only `image_download_web.dart` (`package:web`); re-run after the fix round, still 0 |

## Round 1 — code-reviewer: P0 0, P1 0, P2 3 (fixed, fixed, test added)

Confirmed the same-origin regex is correctly anchored and admits no scheme, no protocol-relative prefix, and no path traversal; traced `package:http`'s actual `BrowserClient` source to confirm a scheme-less relative URL really does resolve against the page's own origin via `window.fetch()`, not something this diff could get wrong. Confirmed every required test from the card's list is present, several with extra coverage beyond the minimum. Confirmed stub/web signature parity and that the stub's "returns false, never throws" is the card's own deliberate choice, not an inconsistency.

Three P2s:
- `_resolveMime` trusted any `Content-Type` merely starting with `image/`, wider than the three types the backend ever actually sends. **Fixed:** now checks against the exact set `{'image/png', 'image/jpeg', 'image/webp'}`; the extension-derived fallback is always used otherwise.
- `_save` (and the shared `save` callback in general) had no try/catch, so a DOM failure would make `saveImageFile`'s "never throws" promise false. **Fixed:** `downloadImage` now wraps the `save(...)` call in a try/catch, returning `false` instead of letting an exception escape; added a test with a throwing fake `save`.
- A trailing-newline bypass attempt against the same-origin regex (`'/api/images/x.png\n'`) wasn't in the test list, though traced and confirmed not exploitable (Dart's `$` without the multiline flag matches only the true end of string). **Fixed:** added as a test case.

## Round 1 — security review: see `security-qr-static-customer-png-download.md`.

## Deferred (written down)

None — every P2 from both reviews (the content-type allowlist and the SVG-adjacent note were the same finding, raised independently by both reviewers; the `fileName` validation gap was also fixed) was addressed in this round.

## Note to the owner (out of scope for this task)

`docs/deploy.md` still has the pre-existing, unrelated uncommitted edit flagged in earlier review reports this session (a real-looking SSH username, one line left half-substituted) — confirmed again by this card's code-reviewer as not part of this diff; still untouched.

## Unverified (owner acceptance)

The file actually downloading in Chrome and the saved image scanning in the owner's payment app; iOS Safari download behavior — both explicitly named by the card as owner acceptance, not checkable in this session.
