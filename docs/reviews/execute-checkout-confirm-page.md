---
task: checkout-confirm-page
status: passed
p0: 0
p1: 0
---

# Review: checkout-confirm-page (code-reviewer)

No security review: UI only. Owner go-ahead with the card defaults on 2026-12-07 (PAYUI8, PAYUI9, PAYUI10, PAYUI11, PAYUI13; PAYUI14a takes the default under PAYUI14 item 3), recorded on the card and in `docs/decisions.md`; PAYUI14 and PAYUI15 were answered on 2026-12-06.

## Changed paths

- `lib/customer/pages/checkout_confirm_page.dart` (new): `CheckoutConfirmPage` shows the customer's name, one read-only row per line (quantity × name, toppings, unit price), the total, the method heading with the chosen method's icon and label, and two stacked buttons: "Thanh toán" and "Quay lại để chỉnh sửa đơn". No permanent estimate note. An empty cart shows the empty text and only the back button. It reads `Cart.instance` through a `ListenableBuilder`. `_checking` and `_leaving` stop a double tap, with a `PopScope`.
- `lib/customer/pages/cart_page.dart`: the button is `customerCheckoutButton`; `_checkout` runs the method and name checks, pushes the confirmation and, on `true`, sends through `_placeOrder` with today's POST body, ids, statuses and hand-off; the method is re-checked before sending (no silent cash fallback); a failure keeps everything and the next tap goes through the confirmation again (PAYUI13); a `_confirming` flag stops a fast double tap opening two confirmations. After the order is accepted, the stored order's total is compared with the confirmed total and a 10-second SnackBar (`customerOrderTotalDiffers`, with a close icon) explains a difference.
- `lib/customer/state/cart.dart`: `Cart.refreshItems` keeps the line of a dish whose `allowToppings` is now false **without its toppings** (merged into the plain line if there is one). A line whose dish or topping is gone from the menu is still removed.
- `lib/shared/l10n/app_*.arb` (all 10), the regenerated `app_localizations*.dart`, `lib/shared/l10n/README.md`, one row in the Language review log of `docs/runbook-local.md`: `customerPlaceOrder` removed (PAYUI15; nothing used it); three new keys `customerConfirmChangedTitle`, `customerConfirmChangedTotal` (`{total}`) and `customerOrderTotalDiffers` (`{total}`, `{confirmed}`).
- Tests: `test/cart_page_test.dart`, `test/customer/cart_menu_integration_test.dart`, `test/customer_l10n_test.dart`.
- For `material-ui-migration`: one more `deprecated_member_use` ignore, in `checkout_confirm_page.dart`.

## PAYUI14, as built

- **Before sending:** on "Thanh toán" the confirmation captures the lines the customer saw, then awaits `MenuState.load()` (which waits for a running load) and compares with the reused `menuChangesFor`. If a price changed or an item or topping is gone, the screen stays open, the cart is updated (`refreshItems`; sold-out dishes are treated like gone ones), an `errorContainer` block lists the changed lines and the new total, and **nothing is sent until the customer taps again**. If the menu can't be loaded, paying is not blocked (the server prices from its own menu; the cart's 409 handling still explains a refusal).
- **After the order:** if the server's total in `MyOrders.orders` differs from the confirmed total, the SnackBar explains it; it works for cash (queued after the thank-you) and over `StaticQrPaymentPage`, without editing either page.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`. The working tree held the QR docs card's unfinished files, so the final check ran on a clean copy of HEAD with only this card's files applied.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test` (+1281), `make format-check`, `make boundaries`, `make check` (first candidate; the trailing `exit=` of four logs was an `echo`'s code, the real codes were seen on the console) | 0 | `co3-*.log` |
| the same five after fix round 1 (`make test` +1286), real exit codes | 0 | `co3r1-*.log` |
| `make check` on a clean copy of HEAD plus this card's files (app +1286, backend +1166) | 0 | `co3-final-check.log` |
| `make check` on CI's pinned Flutter 3.47.7, same copy | 0 (+1286, backend +1166) | `co3-pin-check.log` |

## Findings

**Round 1: P0 0, P1 0, P2 6 (all fixed).**
- **P2-1:** if a dish stopped taking toppings, `menuChangesFor` reported "toppingGone" but `Cart.refreshItems` kept the line, so the second "Thanh toán" found the same change with an unchanged total and never went through until the customer removed the line by hand. **Fixed:** the dish keeps its line without the toppings, and the confirmation shows the true new total. (This is the old cart-errors deferral.) The test serves `allowToppings: false` explicitly, because the helper `menuServing(null)` builds a menu from the cart itself and would hide the case.
- **P2-2:** the capture-before-load race was untested. **Fixed:** a test mounts `MenuPage` under the cart and fails if `seen` is captured after the `await`.
- **P2-3:** the `_leaving` guard was not exercised. **Fixed:** a test calls the handlers of the exiting page directly (plain taps never reach a leaving page, because the navigator absorbs them; the executor's first version passed even without the guard).
- **P2-4:** the 10-second SnackBar could cover the transfer page's buttons. **Fixed:** a close icon, and it replaces the current SnackBar on the transfer path (not on the cash path, which would remove the thank-you).
- **P2-5:** double messaging (the menu page's own SnackBar plus the changes block). **Fixed:** the SnackBar is hidden when the block shows.
- **P2-6:** a stale comment, a weak `cashRect` assert, and a double tap on the cart button could open two confirmations. **Fixed.**

**Re-review 1: P0 0, P1 0, P2 2 (deferred).** The reviewer traced the riskiest change, `Cart.refreshItems`, and found no path where a stripped order is sent without the customer seeing the change.
- **P2-A:** no direct unit test of the new `Cart.refreshItems` branch (strip the toppings; merge into an existing plain line with the quantities summed; `removed: 0, repriced: 1`); only the widget-level tests in `cart_page_test.dart` cover it. **Follow-up:** two cases in `test/cart_lines_test.dart`.
- **P2-B:** on the menu-page path `repriced` counts only a unit-price change, so a stripped **zero-price** topping is dropped without the menu page's message (the confirmation page still names it). A free topping is unlikely. **Follow-up:** count a line as changed when its topping list changed.

Confirmed by the reviewer: the capture order is right (`seen` before the load, so the menu page's listener cannot hide a change); no path sends a price the customer did not see; the after-order total is read from the server's copy and shown only when it differs; the SnackBar is safe if the cart page has closed; none of the roughly 19 rewritten cart tests got weaker.

## Decisions made during the work

- **The confirmation screen does the pre-send check and updates the cart itself.** The second tap can only succeed if the cart reflects the new prices; `refreshItems` is idempotent with the menu page's own listener.
- **Sold-out lines are dropped on that update,** so a sold-out dish is not in the "new total" (the server would refuse it with 409 anyway).
- **A dish that no longer takes toppings keeps its line without the toppings,** not dropped: the dish is still orderable.
- **"Price shown vs price now" is the existing `customerChangePrice` line;** the new total is a separate line. No separate "total before".
- **A menu that cannot be loaded does not block paying.**
- **The post-order explanation is a SnackBar from the cart,** not text on the next page, so `static_qr_payment_page.dart` and `MyOrders` stay untouched.
- **`menuState` is an optional constructor argument of the confirmation page** (default `MenuState.instance`), like the cart.
- **A new heading key** for the changes block, because the cart-errors heading `customerOrderMenuChangedDetail` ("check the cart and order again") doesn't fit before sending.
- **Test changes:** about 19 existing taps now go through `checkout(tester)`; the helper `menuServing` serves a menu that agrees with the cart on its first load (the confirmation's check) and the given list afterwards, with `loads` counting only the later loads so "reloads once" means what it did; the integration test changes the menu at the moment of the 409; `cards fit at 360 px, text x2.0, vi` reads both rects at the same scroll position (same assertion: stacked, cash first, no overlap).

## Unverified

- The whole flow on a phone over Caddy: choose, confirm, back and edit, confirm, then the thank-you or the QR page; browser back on the confirmation screen.
- The 10-second SnackBar over `StaticQrPaymentPage` on a real phone; real Lao, Japanese and Chinese glyph widths (the test font draws squares).
- The nine machine-drafted languages; the Vietnamese texts await the owner's acceptance.
