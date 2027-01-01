---
executor: task-executor
scopes: [customer, docs]
workKinds: [flutter, documentation]
blockedBy: [unpaid-order-blocks-new-order]
---

# Customer menu: cart button at the top right, current order at the bottom

Owner's requests:

- 2026-12-31: "Move the cart icon from the bottom of the UI to top right next to Language choosing icon".
- Added later: "replace the current white space with the cart icon with a space showing the current order detail including items, toppings and total amounts, when they tap on it, let them edit the current order with a "Payment" button".
- Then, on how the tap works: "tap on slide up a component for them to update the cart which is similar to the cart screen (reuse it as a same component if you can), tap on "Thanh toan" will show the current cart screen. Everything else as you chose."

So the white bar at the bottom, which holds the cart button today, becomes a summary of what is in the cart.

This reverses NAV1 (cart button in a bottom bar) and NAV3 (no cart icon in the app bar) from `done/customer-bottom-nav-cart-button.md`. NAV2 stays: the cart opens as its own page.

**Order with other work:** `unpaid-order-blocks-new-order` has uncommitted edits in `menu_page.dart` and `docs/decisions.md`, so commit it first. Afterwards `menu-names-customer-display` (translated names) and `add-food-dialog-amounts` ("x2") must cover the summary bar and the shared dish list too; both cards say so. Never run this card at the same time as another one that edits `menu_page.dart`: `menu-names-customer-display`, `icons-shared-list`, and any food tile or add-food dialog card. It is best run before them.

## Owner decisions

All answered on 2026-12-31: CB3 and CB4 by the owner's requests, the others as proposed ("Everything else as you chose").

| Id | Question | Decision |
|---|---|---|
| CB1 | How does the button look? | A round red button with a white cart, as now but smaller (40 px instead of 56). It leads to paying, so it should stand out more than the globe. |
| CB2 | Which icon is at the far right? | The cart: globe, then cart. The corner is the easiest of the two spots to find and hit. |
| CB3 | What does the bottom bar show? (Decided by the second request.) | Dishes with their amounts and toppings, and the total |
| CB4 | What opens when the bar is tapped? | A panel that slides up over the menu, where the customer changes the order. Its "Thanh toán" button opens the present cart page (name, payment method, confirmation). The list of dishes is one shared widget, used by the panel and the cart page. |
| CB5 | How much of a long order does the bar show? | At most 2 lines of dishes, then "...". The total is always fully visible, and the full list is one tap away. More lines would cover the menu on a phone. |
| CB6 | And with an empty cart? | The bar is hidden, so the menu gets the space. It appears with the first dish. |

The bar at the bottom also leads to the cart, so the top right corner being harder to reach with a thumb no longer matters much.

## Requirements

The code changes are in `lib/customer/pages/menu_page.dart`; `lib/customer/pages/cart_page.dart` (only the split in requirement 5) and new files in `lib/customer/widgets/`.

1. **Move it.** `AppBar.actions` becomes `LanguagePicker`, then the cart button. Remove the `floatingActionButton`, its location and the notched `BottomAppBar`. `LanguagePicker` is shared with the restaurant app: don't change it.
2. **Button.** `IconButton.filled` with a 40 px circle and a tap area of at least 48 x 48. Set its colours explicitly (`primary` and `onPrimary`), because an app bar can pass its own icon colour to the buttons inside it. Same icon, tooltip (`customerCartTooltip`) and action as now.
3. **Badge.**
   - Live item count, hidden when the cart is empty, as now.
   - White with `primary` digits. Today's default red badge would hardly show on the dark red button.
   - Keep it inside the button's `icon`, so screen readers still get one button with the tooltip and the count. No new wording.
   - Counts up to 3 digits must be fully visible: not cut off by the app bar or the screen edge, and not over the globe. A badge grows to the right, so leave space at the right edge, and limit the badge's text scaling to about 1.34 (Flutter limits the app bar title the same way).
4. **Order summary bar**, as the `Scaffold`'s `bottomNavigationBar`, shown while the cart isn't empty:
   - **Text:** one run of `quantity× dish (toppings)` joined by commas, in cart order, e.g. "2× Xôi thịt (Thêm chả), 1× Trà đá", at most 2 lines. Below or beside it the total, with the existing `customerCartTotal` ("Tổng cộng: ..."), never cut off. No new ARB key.
   - **Total:** `Cart.total`, dishes with toppings and drinks. It follows every change at once, also a menu reload that changes a price.
   - **Tap:** the whole bar is one button that opens the panel (requirement 5). An upward arrow shows that. A fast double tap must not open two panels.
   - **Unpaid transfer order:** nothing special here. The bar and the panel work as usual; the cart page shows why a new order can't be placed yet.
   - **Look:** white with a soft top edge, theme text styles; respects the iPhone home bar (`SafeArea`).
   - **Screen readers:** one button that reads the full list (not the shortened text) and the total. It isn't a live region: the "Added" message already speaks after each tap.
   - **Size:** at 360 x 640 with text x2.0 the bar takes at most a third of the screen; use 1 line of dishes there if 2 don't fit.
   - **Bottom of the grid:** the "Added" message sits just above the bar and could cover the last row's "+". Keep the extra `56` of bottom padding for that reason and rewrite its comment. While the bar is hidden, also add `MediaQuery.paddingOf(context).bottom`.
5. **Slide-up panel**, with Flutter's `showModalBottomSheet` (scroll-controlled, safe area, drag handle):
   - **Shared list:** move the cart page's dish cards, with minus, plus and the topping edit (`_canEdit`, `_editLine`), into one widget such as `CartLines` in `lib/customer/widgets/cart_lines.dart`. The cart page and the panel both use it. The cart page must look and behave exactly as before; its name field, payment choice, checks and sending stay where they are.
   - **Content:** the title `customerCartTitle`, the shared list, then the total (`customerCartTotal`) and a full-width button `customerCheckoutButton` ("Thanh toán"). Title, total and button stay visible while a long list scrolls. At large text on a small screen everything scrolls together instead of overflowing.
   - **Height:** as tall as its content, at most about 90% of the screen.
   - **"Thanh toán"** closes the panel, then opens `CartPage`. Back from there shows the menu, not the panel. A double tap opens one page. It sends nothing itself.
   - **Closing:** drag down, tap outside, or back. Changes apply at once, as on the cart page, so closing never loses or undoes anything.
   - **Emptied:** when the last dish is removed, or a menu reload removes it, the panel shows `customerCartEmpty` and the button is off. It doesn't close itself: a topping dialog may be open on top of it.
   - **The cart button at the top right** keeps opening `CartPage` directly.
   - No new text. The panel listens to `Cart` only while it is open.
6. **Comments** in the file that describe the bottom bar or NAV1: bring them up to date.
7. **`docs/decisions.md`:** one line for the move (NAV1 and NAV3 reversed, NAV2 kept), the summary bar, the panel, and the answers to CB1 to CB6.

`CLAUDE.md` needs no edit: it doesn't mention where the cart button is.

## Non-goals

No editing inside the bar, no name, payment method or sending in the panel, no new text, no visible change to the cart page, the "Added" message, the theme, the restaurant app or the backend. No new dependency.

## Tests

In `test/menu_page_test.dart`, group "cart button" (it looks for `FloatingActionButton` and `BottomAppBar` today):

- **Place:** one cart button, inside the `AppBar`, to the right of the globe; no `FloatingActionButton`; tap area at least 48 x 48.
- **Colours:** white icon on `primary`, white badge with `primary` digits, using `customerTheme()`.
- **Badge:** hidden when empty and counts live (existing test, new finder). With 1, 28 and 100 items at 360 px, text x1.0 and x2.0, the badge is inside the app bar and doesn't touch the globe icon. Load the bundled Roboto if the test font's wider digits make this fail.
- **Opens the cart**, and back keeps the chosen tab (existing test, without the bar check).
- **Stays put:** scrolling the grid doesn't move the button.
- **Summary bar, content:** hidden when empty; shows amounts, toppings and the total; follows adding, removing, a topping change and a price change after a menu reload; hidden again when the cart is emptied or the order is placed.
- **Summary bar, long order:** 10 dishes with toppings: at most 2 lines, total fully visible.
- **Summary bar, tap:** opens the panel; a double tap opens one.
- **Panel, editing:** plus, minus and a topping change update the list, the total and the summary bar; closing it (outside tap, drag, back) keeps the changes and the chosen menu tab.
- **Panel, "Thanh toán":** closes the panel and opens the cart page with the same lines; back shows the menu; a double tap opens one page; nothing is sent to the server.
- **Panel, emptied:** by minus and by a menu reload, also with the topping dialog open: note shown, button off, no crash.
- **Panel, layout:** 360 x 640 at text x1.0 and x2.0 in all 10 languages with 1 and 10 dishes: no overflow, every row and the button reachable.
- **Shared list:** the cart page and the panel both use the same widget. The existing cart page tests pass unchanged.
- **Summary bar, screen readers:** one button with the full list and the total.
- **Summary bar, layout:** 360 x 640 at text x1.0 and x2.0 in all 10 languages: no overflow, at most a third of the height.
- **Last row:** with and without the bar, at 360 px and text x1.0, x1.3 and x2.0 the last tile scrolls fully into view and its "+" works. At x1.0, a second tap on that "+" while the "Added" message shows adds a second one.
- **Home bar:** with a 34 px bottom inset, the last tile and the summary bar's text end above it.
- **"Added" message:** showing it doesn't move or cover the cart button.
- **Title:** no overflow at 360 px with text x2.0 in all 10 languages, with 100 items in the cart.
- **Screen readers:** the cart is one button with its tooltip and count, and comes after the globe.

Tests that open the cart by its tooltip should pass unchanged.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| The cart button is at the top right, next to the globe, and opens the cart | place and "opens the cart" tests |
| The badge is live, readable and never cut off | colour and badge tests |
| The bottom bar shows the current dishes, toppings and total, and is hidden for an empty cart | summary bar content tests |
| Tapping it slides up a panel where the order can be changed | summary bar tap and panel editing tests |
| "Thanh toán" there opens the present cart page | panel "Thanh toán" test |
| The cart page is unchanged for customers, and the dish list exists once | existing cart tests; reviewer |
| The last row can be tapped even while the "Added" message shows | last row and home bar tests |
| Nothing overflows at 360 px with text x2.0 in any language | title, summary bar and panel layout tests |
| The restaurant app is unchanged | reviewer: nothing changed in `lib/shared/` or `lib/restaurant/` |
| All gates pass | `make check`, exit code 0 in the review report |
| The button, the summary bar and the panel are easy to notice and use on a real phone, and the last row clears the iPhone home bar | owner; unverified until then |
