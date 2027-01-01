---
task: unpaid-order-blocks-new-order
status: passed
p0: 0
p1: 0
---

# Review: no new order while a transfer order is still unpaid

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1450 app tests, 1240 backend tests) | round 1 candidate |
| `make -j6 --output-sync=target check` | 0 (1455 app tests, 1240 backend tests) | round 2 candidate |
| `make -j6 --output-sync=target check` | 0 (1456 app tests, 1240 backend tests) | final candidate, after the last P2 fixes and archiving |

No security review: no endpoint, parsing, dependency or network change. The app calls `GET /my-orders` with the header it already sends.

## Round 1 (code-reviewer: P0 0, P1 3, P2 7)

- **P1-1, late answer after the 5-second limit. No fault in the code; tests added.** The store already keeps keys the request didn't list and ignores answers older than a live update. Removing either protection makes the matching new test fail.
- **P1-2, unblocking tests didn't use the live stream. Fixed.** They now send events through it, and one test covers a refused stream and the next poll.
- **P1-3, no cleanup test. Fixed.** Leaving the cart removes the listeners on both stores.
- **P2:** fixed: a comment, an unneeded guard removed, a same-frame double tap test, the order number in each button's screen-reader label, missing assertions, a simpler import and an assert. Deferred: see below.

## Re-review 2 (P0 0, P1 0, P2 5)

All three P1 findings closed.

- **P2-A, fixed.** With two `GET /my-orders` at once, the older answer could overwrite the newer one and block the cart until the next poll. Each request now takes a number when it starts. The new test failed before the fix. The reviewer proposed numbering the answers when they arrive; that would have dropped a newer answer that comes second, so the number is taken at the start instead. This fix was made after the re-review and is covered by the test and the final gates only.
- **P2-B, comment added** where the cart is emptied.
- **P2-D, checked, no change.** `_BannerRow` in `menu_page.dart` opens a payment page for transfer orders only.

## Deferred (P2)

- **A dish added while an order is being sent is lost.** On success the cart is emptied completely. This was so before, but the check can make the wait up to 5 seconds longer. Fix: remove only what was sent.
- **P2-E:** the double tap test proves that one order is sent, not which guard stops the second.
- No test for the 20-order limit when another tab's keys are taken over.
- `shortOrderId` sits in a widget file.

## Decisions made during the work

- **Built on `feat/first-visit-language`,** because PR #13 wasn't merged yet and both change the same documents.
- **Pages:** the choice of payment page moved to `payment_page_for.dart`, used by the cart and the menu banner, so both always open the same one.
- **UB2 to UB4** were part of the recommended design; the owner raised no objection.

- **An existing test changed:** "merge numbers of a dropped or capped pair are forgotten" now expects one number per remembered order (5, 4, then exactly 20), because loaded orders get a number too since the P2-A fix. It still proves that forgotten orders leave nothing behind.

## Unverified (owner)

- On a real phone: order by transfer, see the cart blocked, confirm on the tablet, order again without reloading.
- The button text "Mở trang thanh toán" (draft) and the other 9 languages.
