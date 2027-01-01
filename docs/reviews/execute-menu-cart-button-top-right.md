---
task: menu-cart-button-top-right
status: passed
p0: 0
p1: 0
---

# Review: cart button at the top right, current order at the bottom

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1486 app tests, 1240 backend tests) | round 1 candidate |
| `make -j6 --output-sync=target check` | 0 (1490 app tests, 1240 backend tests) | final candidate of this card (round 2) |

No security review: no endpoint, parsing, dependency or network change.

## Round 1 (code-reviewer: P0 0, P1 2, P2 7)

- **P1-1, the panel always fills 90% of the screen. Not so; withdrawn by the reviewer in round 2.** It is as tall as its content. A test now proves it.
- **P1-2, no gate run for the reviewed version. Settled:** the rerun was exit 0.
- **P2-6, real bug, fixed.** With an empty cart, the first "+" on the last row brought up the summary bar and the "Added" message over that "+". The menu now keeps the bar's height free while the cart is empty. The new test failed before.
- **P2-2, fixed.** Two activations of the cart button opened two cart pages. The new test failed before.
- **P2-4, fixed.** One rule decides when the whole panel scrolls, from screen height and text size together. Test for a phone on its side added.
- **P2-1:** no fault (Flutter removes that space itself); now tested. **P2-7:** kept on purpose.

## Re-review 2 (P0 0, P1 2, P2 6)

- **P1-2, closed:** exit 0 recorded above.
- **P1-N1, the diff also held the removed price line of the add-food dialog. Closed by moving it:** the owner asked for that change while this card was in review. It belongs to `add-food-dialog-amounts` and is reviewed there with its complete diff, not here.
- P2-N2 (test the row prices too) is handled in that card as well.

## Deferred (P2)

- A menu-change message would appear behind an open panel. The menu only reloads after Retry or on the cart page, so this can't normally happen.
- With an empty cart there are about 70 px more free space at the very end of a menu list. The height is an estimate for one dish.
- One test loads the real font for the rest of its file.

## Decisions made during the work

- **Run before the previous card was committed.** `unpaid-order-blocks-new-order` was archived but not committed; its files were copied first, so the two can be committed separately.
- **The guard against double activation** is for keyboards and screen readers; Flutter already ignores a second touch.
- **Colour of the panel:** the cream of the pages, so the white dish cards look as on the cart page.

## Unverified (owner)

- On real phones: noticing and reaching the button, dragging the panel, the iPhone home bar, and a real screen reader.
