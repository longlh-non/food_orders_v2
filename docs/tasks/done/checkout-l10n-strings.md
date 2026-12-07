---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: [public-site-l10n-strings]
---

# l10n: texts for the side-by-side payment picker and the order confirmation screen

Planned 2026-12-05 from the owner's request "UI update: Make payment methods choosing easier to see and choose" (quoted in full on `checkout-payment-method-picker`). Strings only: no widget uses them yet. The two UI cards that use them are `checkout-payment-method-picker` and `checkout-confirm-page`.

**Do not start until the owner has answered PAYUI1, PAYUI2 and PAYUI9 below, or has said "use the defaults".** Write the answers in a "Decided by the owner" section at the end of this card before you start.

## Sources

- `lib/shared/l10n/app_vi.arb` (the template, with the `@key` metadata and placeholders), the other 9 `app_*.arb` files, `lib/shared/l10n/README.md`, `test/shared/arb_completeness_test.dart`.
- CLAUDE.md "Languages": edit all 10 files, then commit the regenerated `app_localizations*.dart`.
- Existing keys this card **reuses, not duplicates**: `paymentCash` ("Tiền mặt"), `paymentBankTransferStatic` ("Chuyển khoản", also used by the restaurant app, so its text must not change), `customerTransferOff`, `customerCartTotal`, `customerPricePerItem`, `customerNameLabel`.
- Why this card is blocked by `public-site-l10n-strings`: both add keys to the same 10 ARB files and the same generated files. Running them one after the other avoids merge conflicts.

## Goal

Add these keys to **all 10** ARB files. The names may follow the existing naming more closely; if you rename one, say so in the review. vi drafts use the owner's own words where the request gives them.

| Key | vi draft | en draft | Used by |
|---|---|---|---|
| `customerPayMethodTitle` | Phương thức thanh toán | Payment method | heading above the picker; heading of the method on the confirmation screen |
| `customerPayTransferVietQr` | Chuyển khoản VietQR | Bank transfer (VietQR) | the transfer option in the picker and on the confirmation screen (PAYUI2; if the owner picks plain "Chuyển khoản", **skip this key**: the UI cards then reuse `paymentBankTransferStatic`) |
| `customerChooseMethodFirst` | Vui lòng chọn phương thức thanh toán | Please choose a payment method | the prompt when "Thanh toán" is tapped with no method chosen |
| `customerCheckoutButton` | Thanh toán | Checkout | the cart's button that opens the confirmation screen |
| `customerConfirmTitle` | Xác nhận đơn hàng | Confirm your order | the confirmation screen's app bar |
| `customerConfirmPay` | Thanh toán | Pay | the confirmation screen's main button (places the order) |
| `customerConfirmBack` | Quay lại để chỉnh sửa đơn | Back to edit the order | the confirmation screen's second button |
| `customerConfirmName` | Tên: {name} | Name: {name} | the customer's name on the confirmation screen (PAYUI10; skip if the owner says no) |
| `customerConfirmLine` | {quantity} × {name} | {quantity} × {name} | one order line on the confirmation screen (`quantity` is an `int` placeholder, `name` a `String`) |

- The `@key` metadata in `app_vi.arb` gets a short `description` for each key saying where it appears, so a translator knows the context (for example that `customerConfirmPay` is a button that sends the order, also for cash).
- `customerCheckoutButton` and `customerConfirmPay` are both "Thanh toán" in Vietnamese on purpose (the owner's word for both buttons). They are separate keys so a language can tell them apart (en: "Checkout" / "Pay"), and so PAYUI9's alternative ("Tiếp tục" on the cart) is a one-value change.
- The other 8 languages (`de`, `es`, `fr`, `ru`, `lo`, `ja`, `zh`, `ko`) are machine drafts, like LANG5. Keep "VietQR" as written (a brand name, not translated). Lao and Russian need no plural forms here (no plural placeholders).
- Run `flutter gen-l10n` (it runs on `flutter pub get` / `make test`) and commit the regenerated `app_localizations*.dart` with the ARB change.
- Before adding a key, check that no existing key already says the same thing; if one does, reuse it and say so in the review.
- **Do not remove `customerPlaceOrder` ("Đặt hàng") here.** It is still used until `checkout-confirm-page` replaces it; that card removes it.

## Non-goals

- Using the strings (the two UI cards).
- Changing any existing text, including `paymentBankTransferStatic` (the restaurant shows it) and `customerPlaceOrder`.
- Backend texts (LANG6).

## Tests written with the change

`test/shared/arb_completeness_test.dart` passes: every key in all 10 files. No new test is needed; the UI cards test the texts on screen.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| All 10 ARB files have the new keys with matching placeholders; the generated files are committed | `make test` exit 0 (gate; the completeness test) |
| `paymentBankTransferStatic` and `customerPlaceOrder` are unchanged in all 10 files | `code-reviewer` (review of the ARB diff) |
| Gates | `make analyze`, `make format-check` exit 0 |
| The vi wording | owner acceptance: **pending** until the owner accepts it |
| The other 9 languages | **unverified** machine drafts; add a line to the "Language review log" in `docs/runbook-local.md` only if the owner asks (CLAUDE.md edits are not part of this card) |

## Environment limits

Agents can't judge the wording in 8 of the languages. Nothing here can be seen on screen until the UI cards ship.

## Queue position

After `public-site-l10n-strings` (same files). Before `checkout-payment-method-picker`, which needs these keys.

## Open decisions (owner) — the full list is on `checkout-payment-method-picker`

The ones this card needs: **PAYUI1** (does "chuyển khoản VietQR" mean today's no-amount QR flow), **PAYUI2** (the label), **PAYUI9** (the wording), **PAYUI10** (show the name on the confirmation screen).

## Decided by the owner (2026-12-07)

The owner chose to run the checkout cards, after being told they use the card defaults for PAYUI1 to PAYUI13 (the full text of each is on `checkout-payment-method-picker`). So for this card:
- **PAYUI1:** "chuyển khoản VietQR" means today's no-amount QR transfer (`bank_transfer_static`); the old QR-with-amount flow stays suspended.
- **PAYUI2:** the label is "Chuyển khoản VietQR", a new customer-only key `customerPayTransferVietQr`. `paymentBankTransferStatic` stays unchanged for the restaurant.
- **PAYUI9:** the wording of the table above (cart button "Thanh toán", title "Xác nhận đơn hàng", buttons "Thanh toán" and "Quay lại để chỉnh sửa đơn", prompt "Vui lòng chọn phương thức thanh toán", heading "Phương thức thanh toán").
- **PAYUI10:** show the customer's name on the confirmation screen, so add `customerConfirmName`.
- Already answered earlier: PAYUI14 (no static note; explain real differences, so the price-change texts already exist from `public-site-customer-cart-errors`) and PAYUI15 (the old "Đặt hàng" text is removed by `checkout-confirm-page`, not here).
