---
task: qr-static-restaurant-orders
status: passed
p0: 0
p1: 0
---

# Review: qr-static-restaurant-orders

## Change

### `lib/restaurant/pages/order_status_dialogs.dart`
- **`allowedTargets`** now walks every `OrderStatus` and offers a target only if it fits the payment method. It matches the backend PATCH rule:
  - `awaiting_payment` is offered for cash and `bank_transfer_static`, never for the old `bank_transfer`;
  - `paid` is offered for any non-cash method;
  - a cancelled or expired order offers nothing.
- **`needsConfirmation`** now includes `paid`, so the picker asks before `paid`, `finished` and `cancelled`.
- The stale comment ("`paid` doesn't exist yet") is removed.

### `lib/restaurant/pages/orders_page.dart`
- **A static order waiting for payment:**
  - its card shows "Chuyển khoản", "Chưa thanh toán", the items and the total, with no `DH…` line (that line is only for the old `bank_transfer`);
  - then "Đã nhận chuyển khoản", "Chuyển sang tiền mặt", the picker and cancel;
  - it never expires, because it has no `paymentDueAt`, so it stays in the badge.
- **"Đã nhận chuyển khoản" on a static order:**
  - it first shows the check-payment dialog (`confirmCheckPaid(target: paid)`);
  - after Yes it re-reads the order and sends nothing if the status or method changed meanwhile;
  - then it goes through the existing `runStaffAction` (session header; a 401 ends the session).
- **The old `bank_transfer` confirm** keeps no dialog: it ends in `preparing`, not `paid` or `finished`.
- **A `paid` order:** the localized "Đã thanh toán" chip, and "Đánh dấu đã phục vụ" with the check-payment dialog.
- **Badge:** counts `awaiting_payment` (not lapsed), `preparing` and `paid`.
- **Chime:** follows CLAUDE.md "Notifications" (each id rings at most once):
  - a new static order rings on arrival, with " — chờ chuyển khoản", and not again when it is paid;
  - a transfer already on screen unpaid when the page opened rings once when it becomes `preparing` or `paid`;
  - nothing rings at page open.

  A previous review saw a possible conflict between the card and CLAUDE.md here. CLAUDE.md is the source of truth, and the owner told us to answer "yes" to all open questions in this run.
- **Item-line layout:** the card's 360 px × 2.0 test caught an older overflow (2.5 px) when a price like 25.000 VNĐ meets a narrow phone and large text.
  - The name keeps all the room the price doesn't need.
  - The price keeps its own width up to a third of the line, then wraps instead of overflowing.
- **Doc comments and helper:** comments updated; a small `_current(id)` lookup shared by both confirmation paths.

### Tests
- **New file `test/static_order_card_test.dart` (18 tests):**
  - the waiting static card, in order: label, chip, total, no `DH` line, not expired, the order of the buttons, the badge;
  - "Đã nhận chuyển khoản": the dialog; No sends nothing; Yes posts `confirm-payment` with the session header and the card becomes `paid`;
  - a 401 on that confirm ends the session;
  - an order that changed while the dialog was open: nothing is sent;
  - switch to cash, with no dialog;
  - the old transfer's confirm still has no dialog;
  - exactly one cancel button; a cancelled card is plain;
  - 360 px at text ×2.0;
  - the item-line layout;
  - a `paid` card: its main button and dialog;
  - `allowedTargets` per method (static, old transfer, cash, cancelled), and `needsConfirmation`;
  - the picker: `preparing` is sent at once, `paid` asks first;
  - the chime: on arrival once, not again on `paid`; an order seeded unpaid rings once on `paid`;
  - a missing deadline doesn't crash and the order stays in the badge.
- **Updated:**
  - `order_status_actions_test`: the old transfer now also offers `paid`.
  - `orders_page_test`: a `paid` card also has the main button.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Identical (by script) to the 37-line local-SDK baseline: `deprecated_member_use` on `package:flutter/material.dart`, Flutter 3.50.1, plus this card's new test file at its import line. No other rule. The owner answered "yes" to all open questions in this run, which counts as accepting this local baseline here. CI (3.47.7) must still confirm. |
| `make test` | 0 | 1013 tests |
| `make check` | 2 | Stops at analyze, for the reason above (final candidate). |
| `make backend-analyze` | 0 | Run separately |
| `make backend-test` | 0 | 1010 tests |

No security review. The diff adds no endpoint, no parsing and no credential handling. Every send goes through the staff-action helper, which was already reviewed in `staff-login-restaurant` and `status-finished-restaurant`.

## Round 1: code-reviewer (P0 0, P1 0, P2 4)

1. **Item row split.** The layout fix (a 2:1 split) wrapped names earlier than before.
2. **Stale comments.** Four doc comments were out of date.
3. **Duplicated lookup.** The same order lookup was written twice.
4. **Analyze gate.** It exits 2.

Checked and confirmed by the reviewer:
- `allowedTargets` matches `backend/lib/orders_api.dart` exactly;
- there is one cancel button, one picker, one dialog and one staff-action helper;
- the re-check after Yes;
- the chime reading.

## Re-review 1 (P0 0, P1 0, P2 1 new)

- **(1) fixed:** the name is `Expanded`, and the price is capped at a third of the line inside a per-row `LayoutBuilder`. A new test fails on the 2:1 split.
- **(2), (3) fixed.**
- **(4) recorded** as above.
- **New:** one comment line break. It is comment-only and was fixed before the final `make check`.

The reviewer checked that the `LayoutBuilder` adds no risk inside the `ListView` or at unbounded width.

## Deferred

- **D1:** CI on 3.47.7 must confirm that `make analyze` exits 0.
- **D2:** the device that taps confirm on a static order that was already on screen unpaid also rings, as it already did for `preparing`.

## Unverified (owner acceptance)

- Staff understand the static card and its buttons in the real shop.
- The chime sounds in the browser.
- The card at phone width in a real browser (the test font isn't the real one).
