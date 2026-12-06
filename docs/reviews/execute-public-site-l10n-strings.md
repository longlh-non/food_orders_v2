---
task: public-site-l10n-strings
status: passed
p0: 0
p1: 0
---

# Review: public-site-l10n-strings (code-reviewer)

No security review: strings only, with no security trigger.

## Changed paths

- `lib/shared/l10n/app_*.arb` (all 10): four new keys.
- `lib/shared/l10n/app_localizations.dart` and the nine `app_localizations_<lang>.dart` files, regenerated. Against HEAD they are **additions only: 177 insertions, 0 deletions.**
- `lib/shared/l10n/README.md`: a new section for the keys.
- `docs/runbook-local.md`: one row in the "Strings added after 2026-11-23" table of the Language review log.

| Key | vi text | Used by (a later card) |
|---|---|---|
| `customerOrderMenuChanged` | Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra lại giỏ hàng rồi đặt lại. | cart, 409 |
| `customerOrderTooMany` | Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút. | cart, 429 |
| `customerTransferBusy` | Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền mặt hoặc thử lại sau. | cart, 503 |
| `customerOrderNotFoundHere` | Không tìm thấy đơn này trên thiết bị. Vui lòng hỏi chủ quán. | payment pages, 404 from a key route |

The Vietnamese is the card's draft exactly. The owner accepted it as a default on 2026-12-04 (PS-19), to be checked in the app. The other nine languages are machine drafts and unverified.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test`, `make format-check`, `make boundaries`, `make check` | 0 | `l10n-*.log` |
| `make check` (final, after the German, Spanish and Korean wording fixes and regeneration) | 0 (+1150, backend +1166) | `l10n-final-check.log` |

## Findings: P0 0, P1 0, P2 2 (both fixed)

- **P2-1:** the German and Spanish drafts used the informal "you" (du, tú) while the neighbouring texts in the same files use the formal one (Sie, usted). **Fixed:** both now use the formal register.
- **P2-2:** the Korean "주문이 너무 빠릅니다" ("orders are too fast") read blunt and mildly blaming next to the softer Vietnamese. **Fixed:** "주문이 너무 잦습니다".
- Cosmetic, not changed: the Japanese and Chinese texts use half-width parentheses. Full-width would be more typographically correct.

## Decisions made during the work

- **The card's key names are kept.** They match the `customerOrder*` and `customerPay*` style; `customerTransferBusy` is a cart-level transfer message without "Order" in it.
- **`customerPayNotFound` ("Không tìm thấy đơn hàng.") is not reused for `customerOrderNotFoundHere`.** The new text also says the order is not on this device and tells the customer to ask the shop. The reviewer agreed. No other existing key says the same as one of the four.
- **The nine drafts are shorter than the Vietnamese where that reads more naturally** ("ask the shop" rather than "the shop owner").
- **Formal register in German and Spanish,** the same as the nearby existing texts.
- **The ARBs were edited by appending before the closing brace,** so existing keys are untouched.
- The executor's first gate run passed before the generated Dart files were refreshed. It ran `flutter gen-l10n` by hand and reran all gates.

## Unverified

- The wording of the nine machine drafts, especially Lao, Chinese, Japanese and Korean.
- The Vietnamese wording in the app, which the owner still checks.
