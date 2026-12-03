---
task: qr-static-l10n-strings
status: passed
p0: 0
p1: 0
---

# Review: qr-static-l10n-strings

## Change

Ten keys were added to all 10 ARB files, then the files were regenerated with `flutter gen-l10n`. New keys:

- `paymentBankTransferStatic`. It copies each language's `paymentBankTransfer`. The name follows the existing `paymentCash`/`paymentBankTransfer` style instead of the card's suggested `paymentMethodBankTransferStatic`; no later card uses the suggested name.
- `statusPaid`
- `paymentStaticMessage {amount}`: the owner's vi sentence, verbatim.
- `paymentStaticDownload`
- `paymentStaticDownloadFailed`: vi "Không tải xuống được mã QR". This differs from the card's suggested text, so it can't be confused with `customerQrLoadFailed`.
- `paymentStaticAwaitingStaff`
- `paymentStaticQrSemantics`
- `paymentStaticReference {items}`
- `paymentStaticReferenceCopy`
- `paymentStaticReferenceCopied`

Reused instead of adding keys, and listed in `lib/shared/l10n/README.md`:

- `customerQrLoadFailed` and `commonRetry`, for the image-failure state.
- `customerPayReceived`, `customerPayCashOrder`, `customerPayCancelled`, `customerBackToMenu`, `customerSwitchToCash`, `customerCashHint`, `customerPayActionFailed`.

No key was added for a bank, an account or an account holder.

New test: `test/shared/qr_static_l10n_test.dart`. It checks that the vi sentence is exact with `25.000 VNĐ`, that `{amount}` and `{items}` appear in all 10 files, and that every locale renders the amount.

## Gates

| Command | Exit | Note |
|---|---|---|
| `flutter gen-l10n` | 0 | |
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Exactly 32 issues, all `deprecated_member_use` on `package:flutter/material.dart` (local Flutter 3.50.1; CI pins 3.47.7). One issue in each of 32 files; that file list is the baseline left by `staff-login-restaurant`. No issue of any other rule. This card adds no Dart file that imports material. Pending CI. |
| `make test` | 0 | 883 tests |
| `make check` | 2 | Stops at `analyze`, for the reason above. |
| `make backend-analyze` | 0 | Run separately, because `make check` stopped. |
| `make backend-test` | 0 | 1010 tests, run separately. |

## Round 1: code-reviewer (P0 0, P1 0, P2 4)

Confirmed:
- the vi sentence is verbatim;
- placeholders and metadata are correct;
- all keys are present in all 10 files;
- the generated files look in sync;
- the reuse decisions are sound;
- the test meets the card;
- the non-goals were respected.

Findings:
1. de used the formal "Sie", but the other customer strings use "du".
2. es used "usted", but the other customer strings use "tú".
3. fr `paymentStaticAwaitingStaff` said "la boutique", while the message says "le patron".
4. Process: the analyze gate did not exit 0, and the raw output was missing.

## Re-review 1 (P0 0, P1 0, P2 0 new)

- **P2-1 to P2-3 fixed.** de now uses "du", es uses "tú", fr says "le patron". The files were regenerated. The reviewer confirmed each fix against the generated Dart and the existing customer strings, and that `{amount}` is intact.
- **P2-4 recorded above** with the per-file breakdown. Analyze stays "not passed locally", pending CI.
- Gates after the fix: gen-l10n 0, format-check 0, test 0 (883), analyze 2 (the same 32 infos).

## Deferred

- **Shop word (optional, from re-review):** de uses "Laden" in the new strings and "Lokal" in `customerPayTooLate`, and fr uses "boutique" versus "restaurant". Align them in the language review (`qr-static-docs` / the review log).
- **CI:** confirm that `make analyze` exits 0 on Flutter 3.47.7.

## Unverified (owner acceptance)

- **Wording:** the 9 non-vi drafts, plus the new vi helper lines (`statusPaid`, "Tải mã QR", the awaiting-staff line, the transfer-note texts).
- **Owner's sentence:** it says "vào tài khoản dưới đây", but the page shows only the QR, with no account text. It is kept verbatim as required; the owner may want to know.
- **Rendering:** glyph display in a browser.
