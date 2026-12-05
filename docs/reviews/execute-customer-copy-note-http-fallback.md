---
task: customer-copy-note-http-fallback
status: passed
p0: 0
p1: 0
---

# Review: customer-copy-note-http-fallback

**Not archived.** `make check` exits 2, so the card stays in `docs/tasks/`. The cause is `make analyze`: 37 `deprecated_member_use` infos about `package:flutter/material.dart` on the local Flutter 3.50.1. These are known and unrelated: the same count as before this change, and none are in the new files. Archive the card once `make check` (or CI on the pinned 3.47.7) is green.

## Changed paths

- New, the copy helper (conditional export, the same shape as `image_download`):
  - `lib/customer/clipboard/copy_text.dart`
  - `lib/customer/clipboard/copy_text_logic.dart`
  - `lib/customer/clipboard/copy_text_stub.dart`
  - `lib/customer/clipboard/copy_text_web.dart`
- `lib/customer/pages/static_qr_payment_page.dart`:
  - a `copyText` parameter;
  - `_copyFailed` replaces `_Notice.failed` for the copy button;
  - the new failure text.
- `lib/shared/l10n/app_*.arb` (all 10): the new key `paymentStaticCopyFailed`. The `app_localizations*.dart` files were regenerated with `flutter gen-l10n`.
- Tests:
  - `test/customer/copy_text_logic_test.dart` (new);
  - `test/static_qr_payment_page_test.dart` (updated and extended).

## Gates

First candidate (local Flutter 3.50.1):

| Command | Exit |
|---|---|
| `make format-check` | 0 |
| `make analyze` | 2 (only the 37 known `deprecated_member_use` infos) |
| `make test` | 0 (+1019) |
| `make boundaries` | 0 |
| `flutter build web --release -t lib/customer/main.dart` (compiles the web-only helper) | 0 |

Final candidate, after the P2 fixes:

| Command | Exit |
|---|---|
| `flutter test test/customer/copy_text_logic_test.dart test/static_qr_payment_page_test.dart` | 0 (+37) |
| `flutter build web --release -t lib/customer/main.dart` | 0 |
| `make check` | **2** (stops at `analyze`: the same 37 infos) |
| `make format-check` | 0 |
| `make test` | 0 (+1021) |
| `make backend-analyze` | 0 |
| `make backend-test` | 0 (+1010; the owner has an uncommitted, unrelated edit in `backend/test/orders_payment_static_transitions_test.dart`) |
| `make boundaries` | 0 |

## Findings (code-reviewer, first round): P0 0, P1 0, P2 4

- **P2-1: the pending vi wording is recorded nowhere.** The card's two runbook edits were skipped: the section 4e line, and the "Language review log" entry for the pending vi wording.
  - Reason: section 4e and the log exist only on the unmerged branch `docs/release-deploy-docs`, so editing them on `main` would conflict.
  - **Deferred follow-up:** after that branch is merged, add both:
    1. a 4e line: "on `http://customer.local` copying uses the browser's older copy method; whether it works on each phone browser is the owner's check";
    2. `paymentStaticCopyFailed` in the log's "Payment QR picture" row, as a draft awaiting acceptance.
  - Until then, this report is the record that the vi text "Không sao chép được. Vui lòng tự gõ nội dung trên khi chuyển khoản." awaits the owner's acceptance.
- **P2-2: the `CLAUDE.md` sentence was skipped.** The owner gave no explicit approval for a `CLAUDE.md` edit in this task, and the card says to skip it in that case.
  - **Deferred:** once approved, add to "Payment by bank transfer": "(on plain `http://` it falls back to the browser's older copy method; if both fail, the page asks the customer to type the content)".
- **P2-3: the hidden textarea could disturb focus or screen readers.** **Fixed:** the textarea now has `tabIndex = -1` and `aria-hidden="true"`. Whether Flutter's focus and TalkBack/VoiceOver behave after a copy is owner acceptance (rows 6 and 7).
- **P2-4: two test gaps.** **Fixed:**
  - a widget test that the failure text clears when the order changes;
  - a logic test for "the API returns false, then legacy throws".

## Unverified (owner acceptance)

- That copying works on `http://customer.local` in desktop Chrome, Android Chrome and iPhone Safari, and that the pasted text equals the shown line. This includes whether the tap still counts as a user gesture when the fallback runs. The engine source shows no timer or network wait before the fallback, but only a real browser can confirm it.
- That copying works on the HTTPS deployment.
- The wording of the 8 machine-translated languages. Lao has not been checked at all.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
