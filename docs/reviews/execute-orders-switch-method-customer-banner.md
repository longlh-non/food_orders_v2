---
task: orders-switch-method-customer-banner
status: passed
p0: 0
p1: 0
---

# Review: the customer's banner follows a payment method switch by staff

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1386 app tests, 1240 backend tests) | reviewed candidate |
| `make -j6 --output-sync=target check` | 0 (1386 app tests, 1240 backend tests) | final candidate, after the P2 fixes and archiving |

The gates ran on a working tree that also held the finished, then uncommitted card `restaurant-confirm-payment-popup`. No security review: the card doesn't ask for one and the diff touches no endpoint, JSON parsing, dependency or permission.

## What changed

- The menu page shows one snackbar when staff change the payment method of an unpaid order (2 new strings in 10 languages).
- `MyOrders.switchedToCashHere` remembers switches to cash made on this device, so they are not blamed on the shop.
- Goals 1 and 2 (tap target, cash `paid`) already worked; tests were added. Goal 3 was already covered by `test/static_qr_payment_page_test.dart` ("switched to cash by staff: the cash view").

## Findings (code-reviewer, round 1: P0 0, P1 0, P2 5)

- **P2-1, fixed (wording).** An expired order the customer brings back as cash still shows the usual status message, which the decision row denied. The row now says so; the behaviour is unchanged.
- **P2-2, fixed.** A test left its stub client in the shared `MyOrders`; it is now reset.
- **P2-3, no change.** Goal 3's test exists (see above).
- **P2-4, deferred, needs owner approval.** `CLAUDE.md`, "Notifications", "Customer side" doesn't mention the new snackbar. Proposed sentence: "It also fires when the shop changes the payment method of an unpaid order (not for a switch made on this device)."
- **P2-5, left.** Both were there before: the last-seen map is never pruned, and when two orders change at once only the last snackbar stays.

No P0 or P1, so there was no second round.

## Decisions made during the work

- **The customer's own switch to cash shows no "the shop changed it" message.** It keeps the status too, so a plain comparison would have shown the wrong text. After a refusal the mark is removed; without an answer it stays, because the server may have made the switch.
- **The message shows only while the order is `awaiting_payment`.** Later, "please pay" would be wrong.
- **The check sits in the menu page,** next to the status snackbars, not in `MyOrders`, which shows nothing itself.

## Unverified (owner)

- The row and the snackbar changing on a real phone when staff tap the switch.
- The `vi` drafts, and the other 9 languages.
