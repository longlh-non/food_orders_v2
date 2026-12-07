---
executor: task-executor
scopes: [customer, shared]
workKinds: [flutter, quality-gate]
blockedBy: [checkout-payment-method-picker]
---

# Customer cart: an order confirmation screen before the order is sent

Planned 2026-12-05. Second UI card for the owner's request (quoted on `checkout-payment-method-picker`), covering steps 4 and 5: "người dùng bấm thanh toán -> chuyển sang màn hình confirmation bao gồm order detail kèm phương thức thanh toán đã chọn, nút bấm trên màn hình: 1. Thanh toán, 2. Quay lại để chỉnh sửa đơn -> Người dùng chọn thanh toán -> Như flow cũ". In plain words: "pay" opens a confirmation screen with the order and the chosen method, plus two buttons, "pay" and "go back to edit the order"; "pay" then continues exactly as today.

The default answers assumed here are PAYUI8, PAYUI9, PAYUI10, PAYUI13, PAYUI14 and PAYUI15, listed on `checkout-payment-method-picker`. Copy the owner's answers into a "Decided by the owner" section at the end of this card before you start.

`scopes` includes `shared` only because the card removes the unused `customerPlaceOrder` key from the 10 ARB files (PAYUI15). No security review: UI only, with no endpoint, parsing or dependency change.

## Sources

- `lib/customer/pages/cart_page.dart` after `checkout-payment-method-picker`: `_method` (nullable), the method prompt, the name check, `_placeOrder` (sends, then `MyOrders` / cart clear / hand-off to `StaticQrPaymentPage` or `PaymentQrPage` / thank-you SnackBar and pop), `_sending`, the failure lines from `public-site-customer-cart-errors` (409 menu changed + reload, 429, 503 static → busy text + cash). **Re-read it before you start**; three queued cards change it before this one.
- `lib/customer/pages/payment_method_picker.dart`: `paymentMethodIcon`, `paymentMethodLabel`.
- `lib/customer/state/cart.dart` (`Cart.instance`, `lines`, `total`, `CartLine.unitPrice`, `toppings`).
- `lib/customer/pages/static_qr_payment_page.dart`, `payment_qr_page.dart`: unchanged, they are where the transfer flow continues.
- `lib/customer/pages/menu_page.dart` line ~258: pushes `CartPage` (unchanged).
- Keys from `checkout-l10n-strings`: `customerCheckoutButton`, `customerConfirmTitle`, `customerConfirmPay`, `customerConfirmBack`, `customerConfirmName`, `customerConfirmLine`, `customerPayMethodTitle`; existing `customerCartTotal`, `customerPricePerItem`, `customerCartEmpty`.
- `test/cart_page_test.dart`, `test/customer_l10n_test.dart`.

## Design (PAYUI8 default) in plain words

- The confirmation screen is a **new page**, `CheckoutConfirmPage` in `lib/customer/pages/checkout_confirm_page.dart`, pushed on top of the cart with `Navigator.push<bool>`. It **only shows and asks**: "Thanh toán" closes it with `true`; "Quay lại để chỉnh sửa đơn", the app-bar back arrow and the browser or phone back all close it without `true`.
- The cart page, which is still alive underneath with its name field and chosen method, then sends the order with **today's code**, unchanged: spinner on the cart's button, `MyOrders`, the cart emptied, the hand-off to the payment page or the thank-you.
- Why this, and not sending from the confirmation screen:
  - The send-and-recover code already lives on the cart. That includes cart-errors' menu reload and switch to cash, which both need the cart's state.
  - This design moves none of it, and adds no new state class.
  - The cost: after "Thanh toán", the customer sees the cart again for the moment the request takes, with the spinner on its button, before the payment page or the thank-you appears.
  - Errors show on the cart, which is where the customer fixes them (a changed menu, a busy transfer).

## Goal

1. **`CheckoutConfirmPage`** (a `StatefulWidget`, only for the double-tap flag). Constructor: `customerName` (String), `method` (PaymentMethod). It reads the lines from `Cart.instance` through a `ListenableBuilder`, so a menu reload that changes the cart while it is open is shown at once. One scrollable `ListView` (as on the cart, so nothing overflows at large text):
   - the app bar title `customerConfirmTitle`;
   - `customerConfirmName` with the name (PAYUI10);
   - one read-only row per cart line: `customerConfirmLine` ("2 × Xôi thịt"), the toppings line (`+ Thêm chả`, the same text as the cart) and `customerPricePerItem` (the unit price with toppings, the same as the cart). No +/- buttons;
   - the total, `customerCartTotal(formatVnd(cart.total))`, in `titleLarge` as on the cart. Prices only through `formatVnd`;
   - the heading `customerPayMethodTitle`, then the chosen method's `paymentMethodIcon` and `paymentMethodLabel` in one row (wrapping at large text);
   - at the bottom, full width and stacked (not side by side: "Quay lại để chỉnh sửa đơn" is long at text x2.0): a `FilledButton` `customerConfirmPay`, then an `OutlinedButton` `customerConfirmBack`.
   - **An empty cart** (a menu reload removed every line while the screen was open): show `customerCartEmpty` and only the back button, no "Thanh toán".
   - **No note** about estimated prices (PAYUI14).
   - Colours and text styles from the theme; no hard-coded `fontWeight` / `fontSize`. The file starts with the usual `// ignore: deprecated_member_use (...)` line above the material import (one more for `material-ui-migration`; say so in the review).
2. **Double-tap protection:** the first tap on "Thanh toán" sets a `_leaving` flag and pops with `true`; later taps (and a tap on the back button after it) do nothing. So `Navigator.pop` runs once and can never pop the cart page too. The cart also ignores a `true` that arrives while `_sending` is already true.
3. **Cart page changes:**
   - The button text becomes `customerCheckoutButton` ("Thanh toán", PAYUI9).
   - Tapping it runs the checks from `checkout-payment-method-picker` (method prompt + name SnackBar), and when both pass, pushes `CheckoutConfirmPage(customerName: <trimmed name>, method: _method!)` and awaits the result.
   - On `true`, if still mounted and not sending, it sends exactly as today. Split today's `_placeOrder` into "check" and "send" if that reads better; **the POST body, ids, statuses and hand-off do not change**.
   - Before sending, re-check that the method is still offered. If not, show the prompt and send nothing (no silent cash fallback).
   - On anything else (back), nothing is sent and the cart is exactly as it was: lines, quantities, the typed name and the chosen method (they never left the cart page).
   - **After a failure** the cart shows today's lines (generic, or cart-errors' menu-changed / too-many / transfer-busy), with everything kept. The next tap goes through the confirmation screen again (PAYUI13), with a new order id per send, as today.
   - **Transfer turned off meanwhile** (PAYUI11): no extra `/payment-info` call; the server's 503 is handled by cart-errors (busy text, switch to cash), and the customer confirms again.
4. **Remove `customerPlaceOrder`** (PAYUI15) from all 10 ARB files once nothing uses it (grep `lib/` and `test/`), and commit the regenerated `app_localizations*.dart`. If `lib/dev/demo.dart` or anything else still uses it, keep it and say so in the review.
5. Not changed: `menu_page.dart`, the payment pages, `MyOrders`, `OrderApiClient`, the backend, the restaurant app, `offerAmountQrTransfer`.

## Non-goals

- The picker (done by `checkout-payment-method-picker`).
- Sending the order from the confirmation screen (PAYUI8 alternative).
- A route name or a router package (plain `MaterialPageRoute`, like the rest of the app).
- Showing the server's price before sending, or any new API call.

## Tests written with the change

In `test/cart_page_test.dart`. Add a helper `checkout(tester)` that taps the cart's "Thanh toán", waits for the confirmation screen, and taps its "Thanh toán". Find the two "Thanh toán" buttons scoped to their page (`find.descendant(of: find.byType(CheckoutConfirmPage), ...)`), because in Vietnamese both say "Thanh toán".

**New:**
- **Opens the confirmation, sends nothing yet:** two lines (one with two toppings and quantity 2), a name and cash chosen → the cart's "Thanh toán" shows `CheckoutConfirmPage` with "Tên: An", "2 × Xôi thịt", "+ Thêm chả   + Thêm trứng tráng" (the cart's format), each unit price, the total equal to the cart's, the heading "Phương thức thanh toán", "Tiền mặt" and the cash icon. **No request was sent.**
- **Same for transfer:** with "Chuyển khoản VietQR" chosen, the screen shows that label and the transfer icon.
- **No method / no name never opens it:** the prompt or SnackBar shows and no `CheckoutConfirmPage` is pushed.
- **Back keeps everything:** "Quay lại để chỉnh sửa đơn" → back on `CartPage` with the same lines and quantities, the name field still "An", the same method still selected (semantics `isSelected`), nothing sent. The same for the app-bar back arrow (`goBack(tester)`).
- **Confirm = today's order:** cash → exactly one POST whose body has `customerName: An`, the same `items` (with `id` and `toppings`), `status: preparing`, `paymentMethod: cash` and no `paymentDueAt`; then the thank-you SnackBar, the cart empty and closed. Static transfer → `bank_transfer_static` + `awaiting_payment`, then `StaticQrPaymentPage` with that order's id, and `CartPage` gone.
- **Double tap:** two quick taps on the confirmation's "Thanh toán" → exactly one POST, and the home page under the cart is still there (only one pop).
- **Failure after confirming:** a 500 → back on the cart with "Không thể đặt hàng. Vui lòng thử lại.", lines, name and method kept, `MyOrders` empty. Confirming again sends a **new** id and succeeds. One cart-errors case through the confirmation as well: a 503 on a static order → the busy text and cash selected on the cart.
- **Empty cart on the confirmation:** clear `Cart.instance` while the screen is open → the empty text, no "Thanh toán", the back button works.
- **Layout at 360 px, text x2.0, in `vi`, `lo` and `ja`:** the confirmation screen with a long name, two lines with toppings and the transfer method → no exception; after scrolling, both buttons are fully on screen and their labels whole (each label's rect inside its button's rect).

**Existing tests updated** (they tapped "Đặt hàng", which now opens the confirmation). Each goes through `checkout(tester)` instead. List them in the review:
- `test/cart_page_test.dart`:
  - `empty name: the Vietnamese "enter your name" SnackBar`: taps "Thanh toán"; nothing is pushed;
  - `success: tracks the order, empties the cart, closes`;
  - `Tiền mặt chosen: posts cash + preparing ...`;
  - `Chuyển khoản (static QR set up, old transfer off) ...`;
  - both suspension-switch tests;
  - `$label: transfer disabled with the reason, cash works`;
  - `503 on a transfer order keeps the cart and says so` and the cart-errors tests;
  - `failure ($label): keeps cart and name, says so`;
  - `while sending: button disabled with a spinner, no 2nd send` (the spinner is on the cart's button after confirming; `find.text('Đặt hàng')` becomes "Thanh toán");
  - `a retry after a failure sends a new order and succeeds`;
  - `leaving mid-request: the accepted order is still tracked`;
  - `failure text fits at 360 px (text x$scale)`;
  - `$label fits at 360 px (text x2.0)`.
- `test/customer_l10n_test.dart` `the "enter your name" message follows the language`: the buttons become "Thanh toán" (vi) and "Checkout" (en, or the accepted en text).

All other tests stay green.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| "Thanh toán" on the cart opens a confirmation with name, lines, toppings, total and the chosen method with its icon, and sends nothing | new widget tests, `make test` exit 0 (gate) |
| "Quay lại để chỉnh sửa đơn" and back return to the cart with lines, name and method kept | new widget tests (gate) |
| Confirming sends the same POST body as before this work and opens the same next page (thank-you or `StaticQrPaymentPage`) | new and updated tests (gate) |
| A double tap sends one order and pops once | new widget test (gate) |
| Failures (generic and cart-errors' answers) land on the cart with everything kept; a retry confirms again | new widget tests (gate) |
| Fits at 360 px × text 2.0 in `vi`, `lo`, `ja` | new layout test (gate) |
| `customerPlaceOrder` removed from all 10 ARB files (or kept with the reason); generated files committed | `make test` (completeness test, gate) + `code-reviewer` |
| No change to `OrderApiClient`, the backend, the payment pages, `menu_page.dart` or `offerAmountQrTransfer` | `code-reviewer` (review) |
| `make check` green | `make check` exit 0 (gate) |
| The whole flow on the owner's phone over Caddy: choose, confirm, back and edit, confirm, then the thank-you (cash) or the QR page (transfer); the brief return to the cart while sending is acceptable | owner acceptance on a real phone: **unverified** until done |

## Environment limits

Agents can't open a phone or a browser. The browser's own back button on the confirmation screen (Flutter web history) is owner acceptance; the widget test covers the app-bar back arrow.

## Queue position

Last of the three `checkout-*` cards: after `checkout-payment-method-picker` (same files, needs its picker helpers and nullable method). Nothing else in the queue is blocked by it.

## Decided by the owner

- **PAYUI15 (2026-12-06): yes.** Remove the old "Đặt hàng" text, the `customerPlaceOrder` key, from all 10 ARB files once nothing uses it (step 4 of the requirements above). The other decisions (PAYUI8, PAYUI9, PAYUI10, PAYUI13, PAYUI14) are still unanswered. Until the owner answers them, the defaults on `checkout-payment-method-picker` apply, and the executor says so in the review.
- **PAYUI14 (2026-12-06): no static note, but explain any difference.** The owner's words: "no note, if the showing on page and the final price is different, tell the user what make it different". Requirements that follow:
  1. No permanent "estimated price" line on the confirmation screen.
  2. **When the final price differs from the price shown, the app says why, in plain words, with the lines that changed** (item or topping name, the price shown, the price now, and the new total). Typical causes: the shop changed a price or marked an item sold out while the customer was ordering. The server prices from the menu (MENU-DB3), so its price is final.
  3. **Default mechanism** (the executor asks if a better one is found; it is an open sub-decision, PAYUI14a): when the customer taps "Thanh toán" on the confirmation screen, the app first compares the cart with the current menu (the menu it already loads, refreshed). If a price changed or an item is gone, it shows the difference and asks the customer to confirm again; nothing is sent until they do. After the order is placed, if the server's returned total still differs from the confirmed total (a change in the last seconds), the next screen (the thank-you or the transfer page) shows the same explanation.
  4. The text is a new string in all 10 ARB files, with a vi draft (the other 9 are machine drafts, unverified). It needs tests: a changed price, a sold-out item, a removed topping, no difference (no message), and 360 px × text 2.0 layout in vi, lo and ja.
  5. This works together with `public-site-customer-cart-errors`: its 409 "menu changed" answer should also list what changed, not only ask to check the cart (see that card's note).

## Decided by the owner (2026-12-07)

The owner chose to run the checkout cards with the card defaults (recorded in `docs/decisions.md` and on `checkout-l10n-strings`): PAYUI8 a separate confirmation screen that only shows and asks (the cart sends); PAYUI9 the default wording (the keys from `checkout-l10n-strings`, which are committed); PAYUI10 the customer's name is shown; PAYUI11 no extra `/payment-info` check; PAYUI13 every tap of the cart's "Thanh toán" goes through the confirmation screen, also after a failure; PAYUI14 and PAYUI15 as answered on 2026-12-06 (above). **PAYUI14a (the mechanism) takes the default written under PAYUI14, item 3.**
