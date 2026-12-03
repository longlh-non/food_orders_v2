---
task: status-finished-restaurant
status: passed
p0: 0
p1: 0
---

# Review: status-finished-restaurant

## Change

### New file: `lib/restaurant/pages/order_status_dialogs.dart`
- **`allowedTargets(order, {expired})`** (SF14/SF16): cancelled and expired cards get none. `awaiting_payment` is offered for cash only. `paid`, `ready` and `delivered` are never offered.
- **`needsConfirmation`:** only `finished` and `cancelled`.
- **`confirmCheckPaid`:** one Yes/No dialog with the owner's sentence (`orderCheckPaidNote`), plus `orderChangeStatusFinishedNote` for a move to `finished`.
- **`confirmCancel`:**
  - asks `orderCancelConfirm`;
  - shows `orderCancelPaidNote` only for a non-cash order past `awaiting_payment`;
  - always shows `orderCancelFinalNote`;
  - its Yes button is "Hủy đơn".
- **`pickStatus`:** the list of allowed statuses.
- **No buttons:** all three dialogs use "Quay lại" (`customerBack`). A plain "Hủy" next to "Hủy đơn" or "Đã hủy" would read as "cancel the order".

### `lib/restaurant/pages/orders_page.dart`
- **Sends:** every status change goes through the `runStaffAction` helper from `staff-login-restaurant`. It sends the session header, ends the session on a 401, and never retries.
- **Main button:** `preparing` → "Đánh dấu đã phục vụ" (`finished`), after the check-payment question, cash orders included. There is no "ready" step.
- **Row under the payment buttons:** the "Đổi trạng thái" picker and the cancel button, with cancel last.
- **Confirmations:**
  - `_confirmAndSend` builds the dialog from the order as it is now in the repository.
  - After Yes it reads the order again. If its status, `paymentDueAt` or clock-expiry changed while the dialog was open, nothing is sent and staff see "Đơn này đã được xử lý".
- **Busy:** a card is busy from the first tap, dialog included. Every action button of that card is disabled until the call ends.
- **Failures:**
  - 409: the list is re-read, then staff see `orderChangeStatusCancelled` or `orderChangeStatusNotAllowed`.
  - Other failures: `orderUpdateFailed`.
- **Cash order in `awaiting_payment`:** shows "Chưa thanh toán" and the picker, with no transfer content and no payment buttons. It counts in the badge.
- **Chime, a deliberate narrowing (recorded per code-review P2-2):**
  - The "rings once when paid" exception now applies only to transfer orders, as CLAUDE.md "Notifications" words it.
  - A new id first seen in `awaiting_payment` rings only if it is a transfer.
  - A cash order that staff held in `awaiting_payment` is not a transfer waiting for money. Ringing for it, or saying "chờ chuyển khoản", would be wrong.
  - The badge and expiry rules are unchanged.

### Not done here
- "Đã nhận chuyển khoản" has no check-payment dialog yet. The card says "(when it ships)". For the old `bank_transfer`, `confirm-payment` ends in `preparing`, not `paid` or `finished`, so the question doesn't apply. `qr-static-restaurant-orders` adds the dialog for the static flow, where the result is `paid`.

### Tests
- **New file: `test/order_status_actions_test.dart`** (30 tests):
  - `allowedTargets` for each order kind;
  - the main button, cash and transfer;
  - the cancel button: where it appears, its position, No/Yes, a double tap, failure, the paid note, the order changing while the dialog is open, the payment window running out while the dialog is open, a second dialog blocked;
  - the picker: its list, sends without a dialog, the check-payment question, cancel from a `finished` card, closing it, both 409 texts;
  - the cash `awaiting_payment` card, the chime cases, the badge after `finished`;
  - 360 px at text ×2.0 for both card layouts and every dialog.
- **Updated:**
  - `test/orders_page_test.dart`: the `markServed` helper; the "ready" and "delivered" buttons replaced; the 409 text.
  - `test/restaurant_l10n_test.dart`: the action labels.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Exactly 34 `deprecated_member_use` infos on `package:flutter/material.dart` (local Flutter 3.50.1). That is the earlier 32-file baseline plus this card's two new files, flagged at their import line (`order_status_dialogs.dart:1:1`, `order_status_actions_test.dart:4:1`). No other rule fires. CI (3.47.7) decides. |
| `make test` | 0 | 918 tests (final) |
| `make check` | 2 | Stops at analyze, for the reason above. |
| `make backend-*` | not run | No backend change. They last ran at card 1 of this run and exited 0. |

## Round 1

- **code-reviewer:** P0 0, P1 0, P2 5.
  1. "Hủy" was ambiguous as the No button in the picker and in the check-payment dialog.
  2. The chime narrowing deviates from "unchanged" (recorded above).
  3. A cash order first seen in `awaiting_payment` rang and said "chờ chuyển khoản".
  4. The app has no way to do the "real staff cancel" of an order already cancelled by the expiry.
  5. The cancel dialog's paid note came from a stale order.
- **security-reviewer** (`docs/reviews/security-status-finished-restaurant.md`): P0 0, P1 0, P2 2.
  1. A confirmation could act on an order that changed while the dialog was open.
  2. A double tap in the same frame could open two dialogs.

## Re-review 1

Fixed: code 1, 3 and 5; security 1 and 2. Tests were added for each.

Both reviewers then found the same new P2: the clock-expiry re-check compared both copies of the order at the same clock reading, so it could never fire.

## Re-review 2 (code P0 0 P1 0 P2 0; security P0 0 P1 0 P2 0)

Fixed: the expiry state is now read before the dialog and compared after Yes. A test moves the clock past the deadline while the dialog is open. Both reviewers confirmed the fix and that the test would have failed before it.

## Deferred

- **D1 (code P2-4), owner question:** should the expired card get a "close the window" action? On an order the expiry already cancelled, `cancelled` → `cancelled` is a real staff cancel: it ends the customer's 15-minute renew/switch window. The card says the expired card has no cancel button, so the app can't do it today.
- **D2:** a neutral "close/back" key (e.g. `commonClose`), so restaurant code stops reusing `customerBack`. That belongs to a shared-l10n card.
- **D3 (security note), owner acceptance:** a picker move from a live unpaid transfer to "Đang chuẩn bị" is sent with no dialog. SF14 allows this; the owner limited confirmations to `paid`, `finished` and `cancelled`.
- **D4:** confirm whether `OrderApiClient` puts a timeout on PATCH. A request that never answers keeps that card busy until reload. The payment buttons already behaved this way.
- **D5:** CI on 3.47.7 must confirm that `make analyze` exits 0.

## Unverified (owner acceptance)

- Whether staff find the picker and confirmations clear on the real tablet.
- Whether the extra dialog is too slow in the kitchen.
