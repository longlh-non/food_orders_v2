---
executor: task-executor
scopes: [restaurant, shared]
workKinds: [flutter, quality-gate]
blockedBy: [orders-cash-awaiting-payment-clients, orders-split-restaurant-layout, orders-cash-paid-and-switch-backend]
---

# Restaurant: unpaid cards get "Đã nhận thanh toán", "Hủy đơn này" and a payment-method switch, with popups

Owner, 2026-12-30 (first round, then new requirements and answers the same day, which supersede earlier text where they conflict): a card in the "Waiting for payment" column (`awaiting_payment`) has two big main buttons, "Payment received" and "Cancel this order", plus one **secondary** button that switches the payment method. Tapping the first asks "did you receive the payment?" and lets staff pick the next status; tapping the second asks "do you really want to cancel?"; tapping the secondary asks "change the payment method from X to Y?". Backend and contract changes are **not** in this card: they are done by `orders-cash-paid-and-switch-contract` and `orders-cash-paid-and-switch-backend` (see "Calls").

`blockedBy`:
- `orders-cash-awaiting-payment-clients`: cash orders start `awaiting_payment`; it adds an interim "Đã nhận tiền mặt" button that this card replaces.
- `orders-split-restaurant-layout`: it edits `build` and the card in the same file and owns the column split and the new sort; `orders-split-l10n-strings` and `orders-split-shared-model` are already behind it, so ARB edits are serialized.
- `orders-cash-paid-and-switch-backend`: this card calls the new route (through `OrderRepository`) and PATCHes a cash order to `paid`.

Order: payment-time backend, contract card, new backend card, clients card, layout card, then this one. Each `blockedBy` above is enforced.

## Sources

`lib/restaurant/pages/orders_page.dart` (`_OrderCard` button block around the `isTransfer && (awaiting || expired)` Wrap and the picker/cancel Wrap, `_changeStatus`, `_pickStatus`, `_confirmAndSend`, `_doPaymentAction`, `_busyIds`, `_isExpired`), `lib/restaurant/pages/order_status_dialogs.dart` (`allowedTargets`, `needsConfirmation`, `confirmCheckPaid`, `confirmCancel`, `pickStatus`), `lib/shared/models/order.dart` (`OrderItem`, `Order.total`, `PaymentMethod`), `lib/shared/localized_labels.dart` (`PaymentMethod.localized`), `lib/shared/api/order_repository.dart` (the switch methods added by the backend card), `lib/shared/money.dart` (`formatVnd`), `test/orders_page_test.dart`, the 10 `lib/shared/l10n/app_*.arb`. CLAUDE.md: "Payment by bank transfer", "Notifications", "Languages", "Order rules" (PATCH rules, as changed by the contract card).

## Goal

### 1. The buttons

A card shown in the waiting column (an `awaiting_payment` order that is not lapsed or expired; any payment method) has, stacked full width below the total line, in this order:

1. **"Đã nhận thanh toán"** (new string `orderPaymentReceived`; en "Payment received"): a `FilledButton`. Opens the payment-received popup (section 2).
2. **"Hủy đơn này"** (new string `orderCancelThisOrder`; en "Cancel this order"): an `OutlinedButton` in the error colour, so it is clearly the destructive one. Opens the cancel confirmation (section 3).
3. **Secondary: "Đổi phương thức thanh toán"** (new string `orderSwitchPaymentMethod`; en "Change payment method"): a `FilledButton.tonal` or `TextButton.icon`, **weaker emphasis than the two main buttons**, below them, with at least the default 48 dp tap height. It is **not** a third main button. Opens the method-switch confirmation (section 3b). It appears on **every** waiting card: cash (to static transfer), `bank_transfer_static` (to cash) and the old `bank_transfer` (to cash).

The two main buttons are **big and easy to tap** (owner, 2026-12-30): full width of the card, `minimumSize` height **at least 56 dp** (a minimum, not a fixed height, so the label wraps and the button grows at a large text scale), label text larger than the card's body text (`titleMedium`-sized), at least 12 dp between them. At 360 px width and text scale 2.0 none of the three overflows. All three are disabled (`onPressed: null`) while the card is in `_busyIds`.

**Retired on these cards:** "Đã nhận chuyển khoản" (`PaymentAction.confirm`), the interim "Đã nhận tiền mặt", the "Đổi trạng thái" picker, the old small cancel `TextButton`, and the earlier small "Chuyển sang tiền mặt" text button (its job is now the secondary switch above). Nothing else on the card is tappable: **the card body is not tappable** (owner decision A). Remove `PaymentAction.confirm` and the static-order `confirmCheckPaid(paid)` branch of `_doPaymentAction` if nothing else uses them (`OrderRepository.confirmPayment` and `OrderApiClient.confirmPayment` stay).

**Expired or lapsed transfer cards (left column, shown cancelled)** keep their existing "Chuyển sang tiền mặt" button exactly as today (no new switch popup there).

### 2. The payment-received popup

A new dialog `confirmPaymentReceived(context, order)` in `order_status_dialogs.dart` (next to `confirmCancel`; plain `showDialog`, no new class, no dependency). It returns the chosen `OrderStatus?` (`preparing` or `paid`) or null when dismissed. `scrollable: true`.

Vi draft: "Bạn đã nhận được thanh toán cho đơn hàng gồm {items} với số tiền {total} của khách {customer} chưa? Hãy chọn trạng thái mới cho đơn hàng." (the last sentence is an agent draft).

Buttons, **in this order** (`AlertDialog.actions` wraps them at a narrow width):

1. **"Chuyển sang Đang chuẩn bị"** -> `preparing`. New string `orderMoveToStatus` ("Chuyển sang {status}") with `OrderStatus.preparing.localized(l10n)`. Filled.
2. **"Chuyển sang Đã thanh toán"** -> `paid`, same string with `OrderStatus.paid.localized(l10n)`. Filled tonal. **Shown only for a transfer order** (`bank_transfer_static`, old `bank_transfer`). **Not shown for cash** (owner, 2026-12-30: cash may be `paid`, but only through the picker on left-column cards).
3. **"Hủy"** (`commonCancel`): dismisses, sends nothing. Plain `TextButton`, last.

Barrier or back also sends nothing. The vi labels of the two statuses must read "Đang chuẩn bị" and "Đã thanh toán" (check `app_vi.arb`; otherwise use explicit strings).

- **Items text:** pure helper `orderItemsSummary(Order)`: `quantity× name` per line, toppings after it as ` (+ Thêm chả, + Thêm thịt)`, lines joined by `, `, no accent stripping, no cut. Separate from the customer's `static_transfer_note.dart` (the apps can't share it).
- **Total:** `formatVnd(order.total)` only.
- **Customer name:** as stored, trimmed, in full, wrapped (decision E; up to 200 characters, no ellipsis). Empty or whitespace uses the new fallback `orderCustomerNameMissing` (vi draft "không rõ tên"). The name goes only into the dialog text: no log, no print, no error text.

### 3. The cancel confirmation (owner decisions 2026-12-30)

`confirmCancel(context, order)` is reworded: "Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách hàng." (new string `orderCancelQuestion`; en "Do you really want to cancel this order? Please check with the customer again."), with **"Có"** (filled, error colour, sends the existing cancel PATCH) and **"Không"** (plain, sends nothing), strings `commonYes` / `commonNo` (reuse an existing yes/no key if the ARBs have one). The old title `orderCancelConfirm` is no longer used.

**One text everywhere (owner, 2026-12-30, closes H):** the same dialog serves the waiting column's cancel button, the cancel text button on left-column cards that can be cancelled (`preparing`, `paid`) and the picker's move to `cancelled`. Notes under the question: `orderCancelFinalNote` ("Đơn đã hủy không thể đổi lại.") always; `orderCancelPaidNote` (customer may have paid, refunds by hand) for **any `paid` order** (cash or transfer, since cash can be `paid` now) and for a transfer order in `preparing`. The waiting card shows the question plus the final note only.

### 3b. The payment-method switch confirmation (owner, 2026-12-30)

New helper `confirmSwitchPaymentMethod(context, order)` in `order_status_dialogs.dart` (Yes/No like the cancel one; returns bool). New string `orderSwitchMethodQuestion` (`current`, `other`): vi "Bạn có muốn đổi phương thức thanh toán từ {current} sang {other} không?", en "Do you want to change the payment method from {current} to {other}?"; buttons "Có" / "Không". `current` and `other` are `PaymentMethod.localized(l10n)`.

| Order | Current | Other | Call |
|---|---|---|---|
| cash | Tiền mặt | Chuyển khoản (`bank_transfer_static`) | new `staff-switch-to-static-transfer` via `OrderRepository` |
| `bank_transfer_static` | Chuyển khoản | Tiền mặt | existing `staff-switch-to-cash` |
| old `bank_transfer` | its label | Tiền mặt | existing `staff-switch-to-cash` |

On "Có" the busy and race rules of section 5 apply (re-read the order; if its method, status or expired state changed, send nothing and show `payConflict`). After success the order **stays in the waiting column** (still `awaiting_payment`); the stream updates the card, no local state is invented. A 503 on cash -> static shows the fixed new string `orderSwitchStaticNotSetUp` (vi draft "Chưa cài đặt mã QR chuyển khoản trên máy chủ"); 409 re-reads and shows the conflict text; 401 ends the session through `runStaffAction`; other failures `orderUpdateFailed`. The app does not read `/payment-info` first (open decision C2).

### 4. Left-column cards (everything that is not `awaiting_payment`)

- Main button "Đánh dấu đã phục vụ" (`preparing` or `paid` to `finished`) **sends at once**, no dialog (decision C; remove `confirmCheckPaid` and `needsConfirmation` if unused; keep the strings).
- The "Đổi trạng thái" picker stays on `preparing`, `paid` and `finished` cards. **`allowedTargets` changes in one place:** `paid` is now offered for **every** method including cash (update its doc comment and `fits`); `awaiting_payment` stays offered for cash and `bank_transfer_static`, never for the old `bank_transfer`. Any pick asks the generic confirmation (decision F): "Bạn có chắc muốn đổi trạng thái của đơn hàng từ {from} sang {to} không?" with `commonConfirm` / `commonCancel`. A pick of `cancelled` opens the section 3 dialog. A cash order moved to `paid` here is the only way the app produces cash `paid`.
- A `cancelled` card has no buttons; a `finished` card has the picker but no cancel button.
- A cash `paid` card looks like a transfer `paid` one (paid chip, main button to `finished`), without a transfer content line.

### 5. Busy and race rules

Reuse `_confirmAndSend`'s pattern: the card is in `_busyIds` from the first tap, dialog included. The popup is built from the order as shown; after a pick the order is read again and, if its status, method, `paymentDueAt` or expired state changed, nothing is sent and `payConflict` shows. 409 re-reads and shows the conflict text; 401 ends the session via `runStaffAction`, no retry; other failures `orderUpdateFailed`. The popup pick and the method switch share one send path with `_confirmAndSend`, so the guard and error handling exist once.

### 6. Strings (all 10 `app_*.arb`, placeholders as `String` in `app_vi.arb` `@key` metadata)

New keys: `orderPaymentReceived`, `orderCancelThisOrder`, `orderCancelQuestion`, `commonYes`, `commonNo` (unless existing), `orderPaymentReceivedQuestion` (`items`, `total`, `customer`), `orderMoveToStatus` (`status`), `orderCustomerNameMissing`, `orderStatusChangeQuestion` (`from`, `to`), `orderSwitchPaymentMethod`, `orderSwitchMethodQuestion` (`current`, `other`), `orderSwitchStaticNotSetUp`. `vi` is a draft awaiting owner acceptance (the owner's own words: cancel question, "Có"/"Không", "Đã nhận thanh toán", "Hủy đơn này", the switch question); the other 9 languages are unverified machine drafts. Commit regenerated `app_localizations*.dart`. Newly unused keys stay (removal is a P2 follow-up); `orderSwitchToCash` stays in use by expired cards. The executor does not edit CLAUDE.md's "Wording status".

## Calls

- Payment received, all kinds: `updateStatus` (`PATCH`): `preparing` for every kind, `paid` for the two transfer kinds. **The app no longer calls `confirm-payment`** (decision B); the route and client method stay.
- Picker to `paid` for cash: `updateStatus(paid)`; needs `orders-cash-paid-and-switch-backend` (before it, 409).
- Method switch: cash -> static via the new repository method; static or old transfer -> cash via existing `staff-switch-to-cash`. Both end in `awaiting_payment`.
- No change to `OrderApiClient` or the contract in this card.

## Final matrix

| Card | Main buttons | Secondary | "Đã nhận thanh toán" popup | Cancel | Picker targets |
|---|---|---|---|---|---|
| Cash, `awaiting_payment`, waiting column | "Đã nhận thanh toán", "Hủy đơn này" | "Đổi phương thức thanh toán": Tiền mặt -> Chuyển khoản (Có/Không), new route; 503 fixed text | "Chuyển sang Đang chuẩn bị", "Hủy" (no paid) | Có/Không question, Có = PATCH `cancelled` | none |
| `bank_transfer_static`, `awaiting_payment` | same two | Chuyển khoản -> Tiền mặt, `staff-switch-to-cash` | "Chuyển sang Đang chuẩn bị", "Chuyển sang Đã thanh toán", "Hủy" (PATCH) | same | none |
| Old `bank_transfer`, `awaiting_payment`, live | same two | its label -> Tiền mặt, `staff-switch-to-cash` | same three, PATCH | same | none |
| Expired or lapsed transfer (left, shown cancelled) | none | existing "Chuyển sang tiền mặt" button, unchanged | none | none | none |
| Cash `preparing` | "Đánh dấu đã phục vụ" (at once) + cancel text button | none | none | same question + final note | `awaiting_payment`, `paid`, `finished`, `cancelled` |
| Cash `paid` | same | none | none | same + paid note | `awaiting_payment`, `preparing`, `finished`, `cancelled` |
| Cash `finished` | none | none | none | none | `awaiting_payment`, `preparing`, `paid`, `cancelled` |
| Static `preparing` / `paid` / `finished` | as cash rows | none | none | same; paid note for `paid` and for `preparing` | all except current |
| Old `bank_transfer` `preparing` / `paid` / `finished` | as cash rows | none | none | as static | as static, never `awaiting_payment` |
| `cancelled` | none | none | none | none | none |

Every picker pick that is not `cancelled` asks the generic "từ ... sang ..." confirmation.

## Non-goals

Backend, `OrderApiClient`, the contract, the two-column layout and sort (layout card), a new state class, a new dependency, a tappable card body, expired/cancelled cards' actions, a `/payment-info` call from the restaurant app.

## Docs

Update `CLAUDE.md` where it says the static "Đã nhận chuyển khoản" button ends in `paid` and where it lists the card's buttons ("Payment by bank transfer", "Notifications", the check-payment dialog text); describe the new buttons, popups, the method switch and the cancel text. The `confirm-payment` API row stays. **`CLAUDE.md` is protected: this needs the owner's explicit approval when the card runs.**

## Tests written with the change (`test/orders_page_test.dart`, a small helper test)

- A waiting card (cash, static, old transfer) shows exactly "Đã nhận thanh toán" and "Hủy đơn này" as main buttons plus the secondary "Đổi phương thức thanh toán"; no "Đã nhận chuyển khoản", no "Đã nhận tiền mặt", no picker, no small "Chuyển sang tiền mặt". Main buttons are at least 56 dp high and full width, also at 360 px and text scale 2.0 (no overflow); the secondary is at least 48 dp and weaker; the card body tap does nothing.
- Switch dialog: the localized current and other names for each of the three kinds; "Không", barrier and back send nothing; "Có" calls the right repository method once; the card stays in the waiting column and the count is unchanged; double tap opens one dialog; order changed meanwhile: nothing sent, `payConflict`; 503 shows `orderSwitchStaticNotSetUp`; 409 conflict text; 401 login screen, no retry.
- Popup content: items, `formatVnd` total, customer name (200 characters wrap, no overflow; empty uses the fallback).
- Cash popup has exactly "Chuyển sang Đang chuẩn bị" and "Hủy"; static and old transfer popups have the three buttons in order.
- Each button sends the right call: `preparing` and `paid` as `updateStatus`, never `confirmPayment`; "Hủy", barrier and back send nothing; a double tap sends once.
- Order changed while the popup was open: nothing sent, `payConflict`. 409 and 401 as above.
- Cancel: "Hủy đơn này" opens the question with Có/Không (owner's text); Không sends nothing; Có sends PATCH `cancelled` once. The same question from the left column's cancel button (final note; paid note for any `paid` order and a transfer order in `preparing`) and from the picker's `cancelled`.
- Left column: "Đánh dấu đã phục vụ" sends at once; picker moves open the generic confirmation, "Hủy" sends nothing, "Xác nhận" sends once. `allowedTargets` per method and status: cash lists `paid`; old `bank_transfer` never gets `awaiting_payment`; picking `paid` on a cash `preparing` card sends `updateStatus(paid)` once.
- `orderItemsSummary`: quantity, toppings, several lines, no accents removed.
- Existing tests that expected `confirmCheckPaid`, "Đã nhận chuyển khoản", the small "Chuyển sang tiền mặt" on live cards, a cash picker without `paid`, or the old "Hủy đơn này?" title are updated, not weakened. ARB completeness test passes.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above, one dialog per move, matrix per kind | `make test` (gate) |
| Strings in all 10 ARBs, generated files committed | `test/shared/arb_completeness_test.dart` (gate) |
| No cross-app import, analyze, format | `make analyze`, `make format-check`, `make boundaries` (gates) |
| No new dependency or state class; name not logged; no contract change | `code-reviewer` (review) |
| Wording, size and tap feel on a real tablet and phone; the switch against a real backend and the static QR | owner acceptance, "unverified" until done |

## Open owner decisions (defaults used if unanswered)

Decided by the owner, 2026-12-30: **A** only the big button opens the popup; **B** static and old transfer moves go through `PATCH`; **B2** cash may be `paid` only via the picker, the cash popup stays at "Chuyển sang Đang chuẩn bị" and "Hủy" (side effect: the old flow's log row says `via: patch`, and `confirm-payment`'s deadline guard is gone; the app hides the buttons after the deadline and the sweep cancels within 15 seconds); **C** the payment question only on a move out of `awaiting_payment` to a non-cancel status; **D** drafted wording accepted as drafts; **E** customer name in full; **F** picker moves ask the generic confirmation; **G** the small "Chuyển sang tiền mặt" is replaced by the secondary switch, both directions; **H** one cancel question everywhere.

Still open:

- **C2. Decided 2026-12-30:** the button is always shown and the screen never reads `GET /payment-info`. **If the QR image is missing, the screen shows a message:** the server answers 503 "Static QR transfer is not set up" and the app shows the fixed text `orderSwitchStaticNotSetUp` (vi draft: "Chưa cài đặt mã QR chuyển khoản trên máy chủ"; all 10 ARB files) in a snackbar, the order is unchanged and the busy state is cleared. A widget test with a fake client answering 503 covers it.
- **I. Wording.** The popup's last sentence and the label "Đổi phương thức thanh toán" are agent drafts; all 10 languages are drafts, the 9 non-vi unverified.
- **J. Dismiss label.** The popup's third button is "Hủy" although the card also has "Hủy đơn này". Default as drafted; rename to "Quay lại" (`customerBack`) if staff confuse them.
- **K. Paid note for cash `paid`.** Default: show `orderCancelPaidNote` for any `paid` order. Alternative: transfer orders only.
