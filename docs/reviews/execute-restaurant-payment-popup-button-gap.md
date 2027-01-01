---
task: restaurant-payment-popup-button-gap
status: passed
p0: 0
p1: 0
---

# Review: a gap between the stacked buttons of the payment-received popup

## Gates

| Command | Exit code | When |
|---|---|---|
| `flutter test test/unpaid_order_card_test.dart` | 1, as intended: the four 360 px cases measured 0 instead of 12; the wide case passed | new tests, before the fix |
| `make -j6 --output-sync=target check` | 0 (1391 app tests, 1240 backend tests) | reviewed candidate |
| `make -j6 --output-sync=target check` | 0 (1391 app tests, 1240 backend tests) | final candidate, after archiving |

No security review: the card doesn't ask for one and the diff only changes spacing.

## What changed

`actionsOverflowButtonSpacing: 12` on the dialog in `confirmPaymentReceived`. It applies only when the buttons are stacked, also above "Hủy".

## Findings (code-reviewer, round 1: P0 0, P1 0, P2 3)

- **P2-1, kept.** The new row in `docs/decisions.md` is not at the bottom (see the decisions below).
- **P2-2 and P2-3, done by archiving.** The row's link points to the card in `done/`, and this report exists.

No P0 or P1, so there was no second round.

## Decisions made during the work

- **12 px and this popup only:** the card's defaults. The owner started the card without changing them.
- **The decision row sits just above the last 2026-12-30 row,** because the open pull request #11 adds a row at the bottom and both should merge in either order without a conflict.

## Unverified (owner)

- How the gap looks on a real phone, for a transfer order and a cash order.
