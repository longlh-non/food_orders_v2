---
executor: task-executor
scopes: [restaurant, docs]
workKinds: [flutter, documentation, quality-gate]
blockedBy: []
---

# Restaurant: a gap between the stacked buttons of the payment-received popup

## Sources

- Owner, 2026-12-31, verbatim: "the button of "Chuyen sang Dang chuan bi" and "Chuyen sang Da thanh toan" in phone screen are vertically too close, can you make a gap between them please".
- `confirmPaymentReceived` in `lib/restaurant/pages/order_status_dialogs.dart`: the popup behind "Đã nhận thanh toán".
- `test/unpaid_order_card_test.dart`, group "the payment-received popup".

## Why they touch

`AlertDialog` puts its buttons in one row when they fit, and stacks them when they don't, as on a phone. The space between stacked buttons is `actionsOverflowButtonSpacing`. This popup doesn't set it, so it is 0.

The little space visible today is the invisible touch area around a button (at least 48 px high). A label that wraps to two or more lines fills that area, so the drawn buttons then nearly touch.

## Goal

When the popup's buttons are stacked, there are 12 logical pixels between them.

## Requirements

1. In `confirmPaymentReceived` only, set `actionsOverflowButtonSpacing: 12` on the `AlertDialog`. No new widget, constant or helper.
2. The property applies between all stacked buttons, so "Hủy" gets the same gap above it. That is accepted.

## Non-goals

- No change to the buttons' order, labels, colours or actions, or to the row layout on a wide screen.
- No change to `_ask` or any other dialog (see "Open decisions").
- No change to strings, theme, API, backend or dependencies.

## Tests written with the change

In `test/unpaid_order_card_test.dart`, in the popup group, using the existing `pump`, `tap` and button finders:

| Case | Expect |
|---|---|
| `bank_transfer_static`, 360 px, text x1.0 and x2.0 | `toPaid().top - toPreparing().bottom` and `dismiss().top - toPaid().bottom` are both 12; no exception |
| cash, 360 px, text x1.0 and x2.0 | no `toPaid()`; `dismiss().top - toPreparing().bottom` is 12; no exception |
| `bank_transfer_static`, 1400 px, text x1.0 | all three buttons in one row: same vertical centre, each to the right of the one before |

- **Measure with `tester.getRect(<button finder>)`.** It includes the touch area, so the distance is exactly 0 on today's code. Don't measure the drawn button (its inner `Material`): that distance is not 0 today. Compare with `closeTo(12, 0.01)`.
- **Don't use the default 1000 px for the wide case.** The test font is much wider than Roboto; by estimate the three buttons need about 1,120 px, so at 1000 px they are probably stacked.
- Keep the helper's 1600 px height. The wide test font can make a shorter screen overflow for reasons unrelated to this change.
- Run the new tests once before the code change: the four 360 px cases must fail with 0 instead of 12. The wide case passes before and after; it guards the row layout. Record this in the review report.

## Docs

- Add one row to `docs/decisions.md` for the owner's request, the 12 px and the scope (this popup only), as "Task lifecycle" asks for owner decisions.
- `CLAUDE.md` needs no edit: it describes the popup's buttons, not their spacing.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| 12 px between stacked buttons, row layout unchanged | `make test` |
| Format, analysis, import boundaries | `make check` before archiving |
| Only the named popup changed | `code-reviewer` |
| The gap looks right on a real phone, for a transfer and a cash order | owner; "unverified" until done |

## Open decisions (each has a default, so the card can run)

1. **Size of the gap.** Default: 12 px. It is one number to change.
2. **The yes/no questions too?** `_ask` (cancel, switch method, change status) has the same missing gap, but its short buttons stack only with large text or long translations. Default: no, because the owner named only this popup.
