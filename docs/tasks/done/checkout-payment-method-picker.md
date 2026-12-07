---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: [checkout-l10n-strings, public-site-customer-cart-errors, text-bigger-bolder-theme]
---

# Customer cart: payment methods as two side-by-side cards with icons, nothing preselected

Planned 2026-12-05. First of two UI cards for the owner's request. The second, `checkout-confirm-page`, adds the confirmation screen. This card keeps today's flow after the tap: the cart's button still says "Đặt hàng" and still places the order directly. So the app works and can ship between the two cards.

**Do not start until the owner has answered PAYUI1 to PAYUI7 and PAYUI12 below, or has said "use the defaults".** Write the answers in a "Decided by the owner" section at the end of this card.

No security review: UI only, with no endpoint, JSON parsing or dependency change. The reviewer may still ask for one.

## The owner's request (verbatim, 2026-12-05)

> "UI update: Make payment methods choosing easier to see and choose. Make the payment methods side-by-side: 1, CASH (Tiền mặt) 2, Bank transfer (chuyển khoản VietQR). Now you should use icons or images, searching online for icon or images, searching priority: 1. Dart material, 2. Online, 3. Tell me to choose the; The flow now: khách hàng xem Order detail, bên dưới là phương thức thanh toán side-by-side, nếu người dùng chưa chọn phương thức thanh toán mà bấm thanh toán -> yêu cầu họ chọn phương thức thanh toán, sau khi người dùng chọn phương thức thanh toán thì nút bấm của phương thức đó đã được chọn sẽ đổi màu biểu thị cho việc phương thức thanh toán đó đang được chọn -> người dùng bấm thanh toán -> chuyển sang màn hình confirmation bao gồm order detail kèm phương thức thanh toán đã chọn, nút bấm trên màn hình: 1. Thanh toán, 2. Quay lại để chỉnh sửa đơn -> Người dùng chọn thanh toán -> Như flow cũ"

In plain words: (1) the cart shows the order, with the two methods side by side below it; (2) tapping "pay" with no method chosen asks the customer to choose; (3) the chosen method's button changes colour; (4) "pay" opens a confirmation screen (that part is `checkout-confirm-page`); (5) from there, everything continues as it does today.

## Sources

- `lib/customer/pages/cart_page.dart`: `_method` (today **`PaymentMethod.cash` by default**), `_checkTransfer` (falls back to cash when transfer isn't set up), `_isOffered`, `_paymentChoice` (two `RadioListTile`s in a `RadioGroup`; a third for the suspended `bank_transfer` when `CartPage.offerAmountQr` is on), `_placeOrder` (line `final method = _isOffered(_method) ? _method : PaymentMethod.cash;` silently falls back to cash).
- **Re-read `cart_page.dart` before you start.** `order-privacy-customer-pages` and `public-site-customer-cart-errors` change it first. In particular, cart-errors sets the method to cash after a 503 on a `bank_transfer_static` order. Keep that: it is a visible choice after a server refusal, not a silent default.
- `lib/shared/l10n/app_vi.arb`: the keys from `checkout-l10n-strings` (`customerPayMethodTitle`, `customerPayTransferVietQr`, `customerChooseMethodFirst`), plus `paymentCash` and `customerTransferOff`.
- `lib/shared/models/order.dart` (`PaymentMethod`, `.localized(l10n)`).
- `test/cart_page_test.dart`, `test/customer_l10n_test.dart`, `test/helpers/l10n_app.dart` (after `text-bigger-bolder-theme` it renders with the app theme).
- `docs/tasks/done/customer-cart-payment-method-choice.md`: it chose **cash as the default** ("no default ... rejected"). The owner's new request reverses that (PAYUI4).
- CLAUDE.md "Payment by bank transfer": the cart offers cash and "Chuyển khoản" (`bank_transfer_static`, the shop's own QR picture with no amount). The old `bank_transfer` (a VietQR code with the amount) is suspended (`offerAmountQrTransfer = false` plus a backend constant) and **stays suspended**.

## Goal

1. **A new widget** in `lib/customer/pages/payment_method_picker.dart` (customer-only, invariant 2: the restaurant doesn't need it):
   - `PaymentMethodPicker`: a `StatelessWidget` taking the methods to show (in order), the selected method (`PaymentMethod?`, null = none), which ones are enabled, whether to show the "not set up" reason under a disabled transfer option, and an `onSelected` callback. No state of its own, no `ChangeNotifier`.
   - Two small top-level functions in the same file, which `checkout-confirm-page` reuses: `paymentMethodIcon(PaymentMethod)` and `paymentMethodLabel(AppLocalizations, PaymentMethod)`. The label is `paymentCash` for cash, `customerPayTransferVietQr` (or `paymentBankTransferStatic`, per PAYUI2) for `bank_transfer_static`, and `PaymentMethod.localized` for the suspended `bank_transfer`.
2. **Each option is a large tappable card** (default PAYUI7): a `Card` or `Material` with an `InkWell`, the icon (about 36 logical px) above the label, centred, minimum 48 px tall (tap target).
   - **Selected:** `colorScheme.primaryContainer` background, a 2 px `colorScheme.primary` border, the text and icon in `onPrimaryContainer`, and a small `Icons.check_circle` in a corner. The check mark means the choice isn't shown by colour alone.
   - **Unselected:** the normal surface with a 1 px `outlineVariant` border.
   - **Disabled** (transfer not set up, or still loading): greyed out like Material's disabled colours, not tappable. When `/payment-info` said no, `customerTransferOff` ("Chuyển khoản chưa được bật") appears inside the card under the label. While the check is still running, the card is disabled with no reason text, as today.
   - Colours come from `Theme.of(context).colorScheme` and text styles from `textTheme` roles. **No hard-coded `fontWeight` or `fontSize`** (`text-bigger-bolder-widget-styles` keeps an inventory of those). Icon sizes may be set.
   - **Semantics:** each card is `Semantics(button: true, selected: <bool>, inMutuallyExclusiveGroup: true, enabled: <bool>)`, with the label (and the reason, when disabled) as its text. A screen reader then says "selected" and "disabled".
3. **Layout** (default PAYUI6): a `LayoutBuilder`. The cards sit **side by side** with equal width and equal height (`IntrinsicHeight` + `CrossAxisAlignment.stretch`, or an equivalent) when each card gets at least `MediaQuery.textScalerOf(context).scale(120)` logical px. Otherwise they are **stacked**, full width, in the same order. On a 360 px phone that means side by side up to about text x1.3 and stacked above that. Labels wrap; they are never cut and never overflow. The rule and the number 120 live in one named constant with a comment; tune it if a test shows a cut label, and write the final number in the review.
4. **Order of the options:** 1. Tiền mặt, 2. Chuyển khoản VietQR (the owner's order). When `CartPage.offerAmountQr` is on (tests only; the old flow is suspended), the old `bank_transfer` is a third card after them, following the same layout rule. Its label is today's `PaymentMethod.bank_transfer.localized` (see PAYUI2's caveat).
5. **Cart page changes** (`cart_page.dart`):
   - Replace `_paymentChoice()`'s `RadioGroup` with the heading `customerPayMethodTitle` and a `PaymentMethodPicker`, in the same place: under the name field, above the total.
   - `_method` becomes `PaymentMethod?` and **starts as `null`: nothing is preselected** (PAYUI4). `_checkTransfer` sets it back to `null` (not to cash) if the chosen method turns out not to be offered.
   - **The prompt** (PAYUI5): on tapping the order button with no method chosen, or with a chosen method that is no longer offered, nothing is sent. An inline line `customerChooseMethodFirst` appears **directly under the picker**, in `colorScheme.error`, inside `Semantics(liveRegion: true)` so screen readers announce it. It is scrolled into view the way the failure line is today (`Scrollable.ensureVisible` after the frame). It disappears as soon as a method is tapped. It is not a SnackBar, for the reason already written in `cart_page.dart`: a SnackBar would cover the button.
   - **Both checks in one tap:** with no method **and** an empty name, show both the inline prompt and today's name SnackBar ("Vui lòng nhập tên của bạn"), and send nothing.
   - **Remove the silent cash fallback** in `_placeOrder` (`_isOffered(_method) ? _method : PaymentMethod.cash`): an un-offered or missing method is now the prompt, never a silent switch to cash.
   - Tapping a method while sending does nothing, as today (`_sending` guard).
   - The button text stays `customerPlaceOrder` ("Đặt hàng") in this card. `checkout-confirm-page` changes it.
6. Everything else stays as it is: the POST body, the status per method (`preparing` / `awaiting_payment`), `MyOrders` tracking, the hand-off to `StaticQrPaymentPage` / `PaymentQrPage`, the failure lines from cart-errors, and `offerAmountQrTransfer = false`.
7. The new file starts with the same `// ignore: deprecated_member_use (...)` line above `import 'package:flutter/material.dart';` that every other widget file has. Tell `material-ui-migration` in the review that there is one more ignore to remove (its card says 37).

## Non-goals

- The confirmation screen, and renaming the button to "Thanh toán" (`checkout-confirm-page`).
- Reviving the old `bank_transfer` flow, or changing `offerAmountQrTransfer` or the backend constant.
- Images, logos, new assets or new packages (PAYUI12).
- The backend, `OrderApiClient`, the payment pages, the restaurant app.
- Re-checking `/payment-info` when the order is sent (PAYUI11).

## Tests written with the change

In `test/cart_page_test.dart` (a fake `PaymentClient`, `MockClient`, the `l10nApp` helper with its `locale` parameter). Add a helper `chooseMethod(tester, label)` that scrolls to the option and taps it.

**New:**
- **Nothing preselected:** the cart opens with neither option selected (semantics `isSelected` false on both). Tapping "Đặt hàng" with a name sends **no** request and shows "Vui lòng chọn phương thức thanh toán" under the picker, on screen.
- **No method and no name:** one tap shows the inline prompt **and** the name SnackBar; nothing is sent.
- **Select → highlighted:** tapping "Tiền mặt" makes its card selected (`containsSemantics(isSelected: true, isButton: true, isInMutuallyExclusiveGroup: true)`), shows the check icon on that card only, and hides the prompt. Tapping "Chuyển khoản VietQR" moves the selection (cash's semantics becomes not-selected).
- **Icons:** each card shows its icon (`find.byIcon` for the PAYUI3 choices).
- **Side by side:** at 800 px width and text x1.0 the two cards have the same `top` and the same height, cash on the left.
- **Disabled transfer is not selectable:** with no static QR (and with a failed info call), tapping the transfer card leaves nothing selected; its semantics say not enabled; "Chuyển khoản chưa được bật" is inside it; tapping "Đặt hàng" shows the prompt. Choosing cash then sends `cash` + `preparing`.
- **Layout at 360 px, text x2.0, in `vi`, `lo` and `ja`:** no exception, both cards fully on screen after scrolling, every label whole (no `TextOverflow`, no clipping: the label's rendered rect is inside its card's rect). With transfer disabled too, so the reason text is included. Also at 360 px, text x1.0, `vi`: the cards are side by side.

**Existing tests updated** (they relied on the cash default or on `RadioListTile`). Each now chooses a method first, through the helper or an `openCart(..., method: ...)` parameter. List them in the review:
- `success: tracks the order, empties the cart, closes`: choose cash first.
- `default is Tiền mặt: posts cash + preparing, no paymentDueAt`: **replaced** by "Tiền mặt chosen: posts cash + preparing, no paymentDueAt" (the "nothing preselected" test above covers the default).
- `two choices: cash and "Chuyển khoản"; the old transfer is not offered`: finds the two picker options instead of `RadioListTile`, with the label from PAYUI2.
- `Chuyển khoản (static QR set up, old transfer off): posts bank_transfer_static ...`: the label.
- `with the suspension switch on, the old choice is back and follows transferEnabled`, and `with the switch on but transferEnabled false, the old choice is shown disabled`: three picker options instead of three `RadioListTile`s.
- `$label: transfer disabled with the reason, cash works` (3 cases): tap cash explicitly before ordering.
- `503 on a transfer order keeps the cart and says so` (and the cart-errors 409 / 429 / 503 tests, whatever they are called by then): choose the method first.
- `failure ($label): keeps cart and name, says so` (3 cases), `while sending: button disabled with a spinner, no 2nd send`, `a retry after a failure sends a new order and succeeds`, `leaving mid-request: the accepted order is still tracked`, `failure text fits at 360 px (text x$scale)` (4 cases), `$label fits at 360 px (text x2.0)` (2 cases): choose cash (or transfer, where the test picks it) first.
- `placeButton()` is `find.byType(FilledButton)`: the picker must not use `FilledButton` (or the finder becomes the button by its text).
- `test/customer_l10n_test.dart` `total, line price and payment choice follow the language`: "Bank transfer" becomes the en text of the PAYUI2 label (for example "Bank transfer (VietQR)").
- `test/cart_lines_test.dart` `cart page` group: should pass unchanged. If not, say why in the review.

All other existing tests stay green.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Nothing is preselected; ordering without a method shows the inline prompt and sends nothing | new widget tests, `make test` exit 0 (gate) |
| The chosen card is highlighted, has a check icon and reports `selected` to screen readers; the other doesn't | new widget tests (gate) |
| A transfer that isn't set up can't be chosen and shows today's reason | new widget test (gate) |
| Side by side at normal size; nothing overflows or is cut at 360 px × text 2.0 in `vi`, `lo`, `ja` | new layout tests (gate) |
| The POST body, statuses, payment-page hand-off and failure handling are unchanged once a method is chosen | updated existing tests (gate) |
| No silent cash fallback is left in `cart_page.dart`; no hard-coded `fontWeight` / `fontSize` in the new widget; the old flow is still suspended (`offerAmountQrTransfer == false`) | `code-reviewer` (review) |
| `make check` green (format, analyze, test, backend, boundaries) | `make check` exit 0 (gate) |
| Easy to see and tap on the owner's phone; the colour change is clear; the icons read as "cash" and "QR transfer"; labels look right in Vietnamese and in one other script | owner acceptance on a real phone: **unverified** until done |

## Environment limits

The test font draws every glyph as a box and ignores weight, so the tests prove "fits and isn't cut", not "looks good". The real look of Lao, Japanese and Chinese labels in the cards, and of the icons, is owner acceptance. The Material icon font is tree-shaken in web builds; a missing icon would show as an empty box only in a browser.

## Queue position

- After `checkout-l10n-strings` (needs the keys).
- After `public-site-customer-cart-errors`, the last queued card that edits `cart_page.dart` and `cart_page_test.dart` (it already waits for `order-privacy-customer-pages`, which edits the same files).
- After `text-bigger-bolder-theme`: it adds `ja` to `test/customer_l10n_test.dart`, which this card also edits. And the new 360 px tests should be written against the final text size, not broken by it later.
- `text-bigger-bolder-widget-styles` touches only `menu_page.dart`, so the order between it and this card doesn't matter.
- Then `checkout-confirm-page`.

## Open decisions (owner), with the defaults assumed above

These cover all three `checkout-*` cards.

- **PAYUI1: what "chuyển khoản VietQR" means.** Default: **today's no-amount QR transfer** (`bank_transfer_static`, the shop's QR picture, set up with `STATIC_QR_IMAGE`). The old QR-with-amount flow (`bank_transfer`) **stays suspended**; nothing here brings it back.
- **PAYUI2: the label of the transfer option.** Default: **"Chuyển khoản VietQR"**, the owner's words, as a new customer-only key. The restaurant app keeps "Chuyển khoản" (`paymentBankTransferStatic`), unchanged. Alternative: keep plain "Chuyển khoản" (no new key). Caveats:
  - "VietQR" is only accurate if the shop's QR picture is a VietQR / NAPAS code. Usually such a code shows the VietQR mark; the owner can check the picture.
  - If the suspended old flow (which really is a VietQR code with the amount) is ever revived, the two labels must be sorted out first (CLAUDE.md already says the old one needs its own label).
- **PAYUI3: the icons** (Material icons, `Icons.*` from the Flutter SDK, no dependency, no asset; all found in the installed SDK 3.50.1's `icons.dart`):
  - Cash: **`Icons.payments`** (banknotes). Alternative: `Icons.money` (a single banknote). Also present: `Icons.local_atm`, `Icons.attach_money` (a dollar sign, so not a good fit for VND).
  - Transfer: **`Icons.qr_code_2`** (a QR code; matches "VietQR" and the picture the customer will scan). Alternative: `Icons.account_balance` (a bank building). Also present: `Icons.qr_code_scanner`, `Icons.qr_code`.
  - Selected mark: `Icons.check_circle`.
  - The CI pin (Flutter 3.47.7) isn't installed on this machine, so its icon list wasn't checked. These icons have been in Flutter for years; CI's `make check` will confirm.
- **PAYUI4: nothing preselected.** Default: **yes, as the owner asked**. This **changes today's behaviour**: cash is preselected now, a choice made by `customer-cart-payment-method-choice` "so nobody pays by transfer by accident". With no default, every customer taps once more. Kept: after a 503 on a transfer order, the cart switches to cash for the customer (`public-site-customer-cart-errors`).
- **PAYUI5: how "choose a method first" looks.** Default: **an inline red line under the picker**, announced to screen readers and scrolled into view. A missing name is reported at the same time, with today's SnackBar. Alternatives: a SnackBar (it covers the button), or a dialog (one more tap to close).
- **PAYUI6: layout on narrow screens or large text.** Default: **side by side, stacked only when each card would be narrower than about 120 px × the text scale** (on a 360 px phone: side by side up to about text x1.3). Alternative: always side by side, with labels wrapping onto more lines.
- **PAYUI7: the selected look.** Default: the brand's tinted background, a 2 px brand-colour border and a check mark. Alternative: colour only (the owner's wording), but a colour-only cue is hard for colour-blind customers.
- **PAYUI8: the confirmation screen** (`checkout-confirm-page`). Default: **a separate screen** pushed on top of the cart. "Thanh toán" there closes it and the cart sends the order exactly as today, with the spinner and any error shown on the cart. Alternative: the confirmation screen sends the order itself, keeping the spinner and errors on that screen. More code: the chosen method and the cart-errors recovery (menu reload, switch to cash) would have to move out of the cart page.
- **PAYUI9: the wording.** Defaults (vi): the cart button **"Thanh toán"**; the confirmation title **"Xác nhận đơn hàng"**; its buttons **"Thanh toán"** and **"Quay lại để chỉnh sửa đơn"**; the prompt **"Vui lòng chọn phương thức thanh toán"**; the heading **"Phương thức thanh toán"**. Alternative: the cart button says **"Tiếp tục"** (continue), since it doesn't pay yet, and only the confirmation button says "Thanh toán". Note that for cash, "Thanh toán" places the order; the money is paid at the counter.
- **PAYUI10: show the customer's name on the confirmation screen.** Default: **yes** ("Tên: An"), so a typo is caught. Alternative: no.
- **PAYUI11: transfer turned off between choosing it and confirming.** Default: **no extra check**. The cart asks `/payment-info` once, when it opens. If the server then refuses (503), `public-site-customer-cart-errors` shows "transfer busy", keeps the cart and switches to cash, and the customer confirms again. Alternative: ask `/payment-info` again before the confirmation screen opens (one more request, still not airtight).
- **PAYUI12: images or logos.** Default: **none**; Material icons only (priority 1 of the request).
  - If the owner rejects the icons, the next step is priority 3: the owner picks from candidate pictures or icon sets. Agents had no web access while planning, so no online candidates were looked up.
  - Each picture would be a new asset (a `pubspec.yaml` `assets:` entry, which needs the owner's approval), with its licence recorded next to it. An icon package would need approval as a dependency (invariant 5).
  - **The VietQR logo and any bank's logo are trademarks.** Don't use them without the owner's explicit decision, and check the brand's usage rules first.
- **PAYUI13: after a failed order, confirm again?** Default: **yes**. Every tap of the cart's "Thanh toán" goes through the confirmation screen. Alternative: after a failure, the cart's button sends directly.
- **PAYUI14: a note that the total is an estimate.** Default: **no note**. The backend prices orders from the menu (MENU-DB3), and if prices changed, `public-site-customer-cart-errors` shows "menu changed" and reloads the cart. So the confirmed total and the server's total differ only in that case, and then nothing is ordered. Alternative: a small line "the shop's price is final".
- **PAYUI15: remove the old "Đặt hàng" text.** Default: **yes**. `checkout-confirm-page` deletes the then-unused `customerPlaceOrder` key from all 10 ARB files.

## Decided by the owner

- **PAYUI15 (2026-12-06): yes.** The old "Đặt hàng" text is removed by `checkout-confirm-page`. All other PAYUI decisions are still unanswered (defaults apply until the owner answers).
- **PAYUI14 (2026-12-06): no static note; explain real differences.** The owner's words: "no note, if the showing on page and the final price is different, tell the user what make it different". So no "estimated price" text on the cart or the confirmation screen, but whenever the price shown and the final price differ, the app tells the customer **what made it different** (see `checkout-confirm-page`, "Decided by the owner"). The server's menu price stays the final price (PS-2).
