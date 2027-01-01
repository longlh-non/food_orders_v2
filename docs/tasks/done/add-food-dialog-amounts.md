---
executor: task-executor
scopes: [customer, restaurant, shared, docs]
workKinds: [flutter, documentation]
blockedBy: [unpaid-order-blocks-new-order]
---

# Dish dialog: choose how many of each topping and drink

## Source

Owner request, 2026-12-31: "Edit AddFoodDialog UI: No total money show on the page [...] Let user choose the amount they want instead of a selectbox -> Do it for drink as well".

**Before starting:**
- Planned after `menu-tile-white-space` only because both edit nearby code. The owner asked to run this one first (2026-12-31), so that block was removed.
- `CLAUDE.md`: **approved by the owner on 2027-01-01**, only for the two sentences in requirement 6.
- Merge PRs #11 and #12 first (same `orders_page.dart`).
- Don't run at the same time as `icons-shared-list` or `menu-names-customer-display` (same files). Best before `menu-names-customer-display`. If `icons-shared-list` is already done, use `AppIcons`.

## Owner decisions

AM1 and AM2 answered on 2026-12-31. AM3 to AM6 are defaults.

| Id | Question | Decision |
|---|---|---|
| AM1 | Show a total in the dialog? | No. The present money line ("Xôi thịt: 35.000 VNĐ", dish plus toppings) goes away and nothing replaces it. Each row keeps its own price; the total is in the cart |
| AM2 | An amount for the dish itself too? | No. The dish is added one at a time; more with "+" in the cart |
| AM3 | Highest amounts | Toppings: 10 per dish in total, the server's limit. Drinks: 10 of each per tap on "Thêm"; more in the cart |
| AM4 | Changing the toppings of a cart line with 3 dishes: is the amount for each dish? | Yes, as today: the change applies to every dish of that line |
| AM5 | "2× Xôi thịt, + Thêm chả x2" could be read as 2 or 4 chả. Add "(mỗi phần)" (each)? | Yes, only when both numbers are above 1 |
| AM6 | Group repeats in the CSV and Excel files too? | No. They write "Thêm chả" twice, and the sums are right. A small backend card can change it later |

## Design

**No server change.** One dish may already carry the same topping several times ("a double portion", at most 10 toppings), so 2 × chả is sent as chả twice. The server prices each one.

**The choice stays a plain list with repeats.** `AddFoodChoice` keeps its shape, and `Cart.add` needs no amount parameter: the menu page already adds each drink in the list once.

**Repeats are grouped when shown, by one small shared function** that turns names into `Thêm chả x2, Thêm thịt`. Both apps need it, so it lives in `lib/shared/`. It uses a plain letter "x": the transfer note only allows simple characters and would silently drop "×".

## Requirements

1. **Dialog rows** (`add_food_dialog.dart`): name and price, then minus, number, plus, instead of a tick box.
   - Starts at 0, or at the line's present amounts when editing. Leaving everything at 0 is allowed.
   - Minus is off at 0. At 10 toppings in total every topping's plus is off and a short text says why. A drink's plus is off at 10. A sold-out drink shows "Hết hàng" and both buttons are off.
   - Buttons have a 48 px tap area and a tooltip naming the item, which is also the screen-reader label. The new amount is announced after a tap, with the item's name. Works by keyboard (Tab, Enter, Space).
   - At 360 px and large text the buttons move below the name instead of squeezing it.
2. **Money line** (AM1): already removed on 2026-12-31 at the owner's request, with its text key and a test in `test/add_food_dialog_test.dart`. Don't bring back any total, also not when editing a cart line.
3. **Cart** (`cart.dart`):
   - `CartLine` keeps repeats. Two lines are the same when the dish and the **amount of each topping** match, in any order; equality and hash code must agree.
   - Price, merging, `changeToppings`, `refreshItems` and "+" in the cart keep the repeats.
4. **Show amounts** on the menu's order summary bar (from `menu-cart-button-top-right`, if done), the cart line (after that card, the shared dish list of the cart page and the slide-up panel), the confirmation screen, the restaurant's order card, the payment popup (`orderItemsSummary`), the transfer note, and the "Đã thêm ..." message for drinks. An amount of 1 looks exactly as today. AM5 applies to all of these except the transfer note and the message.
5. **Texts:** new keys in all 10 ARB files. Vietnamese drafts: "Tăng số lượng: {name}", "Giảm số lượng: {name}", "Tối đa {max} topping cho mỗi món", "mỗi phần". Note in `lib/shared/l10n/README.md` that they are unaccepted drafts and the other languages are unverified.
6. **Docs:** decisions AM1 to AM6 in `docs/decisions.md`. In `CLAUDE.md`, two sentences: the app sends an amount of a topping as repeats, at most 10 per dish; the screens and the transfer note show repeats as "x2", the CSV and Excel files don't.

7. **Added by the owner on 2026-12-31:** "edit the Edit icon to text "Thay Doi Mon An"". Later the same day: "Change "thay doi mon an" to "Chinh sua mon an"". The pencil next to a dish in the cart and the slide-up panel becomes the text "Chỉnh sửa món ăn" under it (`customerChangeDish`, 10 languages). Tapping works as before.

## Non-goals

No backend or API change, no new topping (see `new-toppings-egg-and-vegetables`), no typing of numbers, no limit on cart quantities, no new dependency.

## Tests

- **Dialog:** plus and minus change the number; minus off at 0; nothing chosen adds the plain dish; the 10-topping limit across several toppings, and plus works again after a minus; the drink limit; a sold-out drink; editing starts at the present amounts; cancel changes nothing.
- **No total:** no summed price in the dialog, when adding or editing, whatever is chosen; each row still shows its own price.
- **Cart:** chả twice and chả once are different lines; the same amounts in another order are one line; price, order lines sent, editing into an existing line, a price change and a removed topping, all with repeats. The present test "a topping picked twice counts once on the line" is reversed on purpose; say so in the review.
- **Sending:** 2 chả and 3 trà đá send chả twice on the dish line and one drink line with quantity 3.
- **Display:** the shared function (none, single, repeated, mixed order); each place in requirement 4 with an amount of 2; amount-1 texts unchanged; "(mỗi phần)" only when both numbers are above 1; the transfer note says "x2", stays plain ASCII and at most 50 characters. An order with repeats made before this change reads correctly.
- **Accessibility:** labels, announced amount, 48 px targets, keyboard.
- **Layout:** 360 px at text x1.0 and x2.0 in all 10 languages, with "Thêm rau (giá, cải, ngải cứu, ...)" and a sold-out drink: no overflow, every row and button reachable.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Customers choose amounts for toppings and drinks | dialog and sending tests |
| An order can't exceed the server's 10 toppings per dish | limit test |
| Different amounts never merge into one line | cart tests |
| Kitchen, cart, confirmation and transfer note show the right amounts | display tests |
| The dialog shows no total | "no total" test |
| Nothing overflows at 360 px with text x2.0 | layout tests |
| Texts complete in 10 languages | `test/shared/arb_completeness_test.dart` |
| All gates pass | `make check`, exit code 0 in the review report |
| Easy to use on a real phone, and a real screen reader says the amounts | owner; unverified until then |
| Vietnamese drafts accepted | owner |

## Release

Both web builds. The backend stays as it is. Release the restaurant app first or together; a tab not yet reloaded still shows the right toppings, written twice.
