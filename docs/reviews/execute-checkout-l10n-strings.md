---
task: checkout-l10n-strings
status: passed
p0: 0
p1: 0
---

# Review: checkout-l10n-strings (code-reviewer)

No security review: strings only. Owner go-ahead: the card defaults for PAYUI1 to PAYUI13 (2026-12-07, recorded on the card and in `docs/decisions.md`).

## Changed paths

- `lib/shared/l10n/app_*.arb` (all 10): nine new keys, appended before the closing brace. The only edit to an existing line is the comma added to the old last entry.
- `lib/shared/l10n/app_localizations.dart` and the ten `app_localizations_<lang>.dart` files, regenerated: **366 insertions, 0 deletions** against HEAD.
- `lib/shared/l10n/README.md`: a new section "Checkout: payment picker and order confirmation".
- `docs/runbook-local.md`: one row in the "Strings added after 2026-11-23" table of the Language review log.

| Key | vi text |
|---|---|
| `customerPayMethodTitle` | Phương thức thanh toán |
| `customerPayTransferVietQr` | Chuyển khoản VietQR |
| `customerChooseMethodFirst` | Vui lòng chọn phương thức thanh toán |
| `customerCheckoutButton` | Thanh toán |
| `customerConfirmTitle` | Xác nhận đơn hàng |
| `customerConfirmPay` | Thanh toán |
| `customerConfirmBack` | Quay lại để chỉnh sửa đơn |
| `customerConfirmName` | Tên: {name} |
| `customerConfirmLine` | {quantity} × {name} |

`customerPlaceOrder`, `paymentBankTransferStatic` and `paymentCash` are unchanged. No widget uses the keys yet.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `flutter gen-l10n` (generated files additions only) | 0 | by hand |
| `make analyze`, `make test` (+1202), `make format-check`, `make boundaries`, `make check` (backend +1166) | 0 | `co1-*.log` (`co1-check.log` is the final; no file changed after it) |

## Findings: P0 0, P1 0, P2 2

- **P2-1:** in `app_ko.arb` the cart button ("결제하기") and the confirm button ("결제") are close to each other. Acceptable for an unverified draft; a fluent reviewer could choose a clearer split. **Accepted.**
- **P2-2:** the README says only "natural short text in the others" and doesn't say that es and fr use one word for both buttons ("Pagar", "Payer"), while de, ru, ja and zh use two. **Accepted:** minor doc gap; the choice is recorded below.

Confirmed by the reviewer: all nine keys are in all ten files with the right `@key` metadata and placeholders; every generated file has the nine new members with the right signatures; the vi texts match the card exactly; the de and es register is formal; "VietQR" is kept everywhere; no existing key already said the same thing.

## Decisions made during the work

- **`commonConfirm` ("Xác nhận") is not reused** for the title or buttons: the owner's wording is "Xác nhận đơn hàng", and the card gives a separate key.
- **Cart button and confirm button:** de ("Zur Kasse" / "Bezahlen"), ru ("К оплате" / "Оплатить"), ja ("お会計へ" / "支払う") and zh ("去结算" / "支付") use two different words so a language can tell the two buttons apart; es ("Pagar"), fr ("Payer") and lo use one word for both; ko is "결제하기" / "결제".
- **Register:** formal in de and es. `fr` uses "Nom : {name}" with the French space before the colon and needs no apostrophe, so ICU quoting is not triggered. `ja` and `zh` use full-width punctuation.
- **`customerConfirmLine` is "{quantity} × {name}" in all ten languages.**
- **The README and the runbook mark the vi texts as the owner's words awaiting acceptance, and the other nine as unverified machine drafts.**

## Unverified

- The wording of the nine machine-drafted languages, especially Lao, Chinese, Japanese and Korean.
- The Vietnamese wording in the app, which the owner still accepts.
