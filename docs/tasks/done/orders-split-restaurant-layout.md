---
executor: task-executor
scopes: [restaurant]
workKinds: [flutter, quality-gate]
blockedBy: [orders-split-shared-model, orders-split-l10n-strings, orders-cash-awaiting-payment-clients]
---

# Restaurant: orders screen in two columns (tablet) or two tabs (phone)

If the owner chose D1 = "use `placedAt`", drop `orders-split-shared-model` from `blockedBy` and sort by `placedAt` instead of `sortTime`.

Owner, 2026-12-30 (new requirements, superseding the earlier reading of D4): the left list is sorted by payment time first, then by status in the order preparing, paid, finished, cancelled. The buttons of the waiting cards are **not** changed here: they are rewritten by `restaurant-confirm-payment-popup`, which runs after this card.

## Sources

`lib/restaurant/pages/orders_page.dart` (build, `_OrderCard`, `_onRepoChanged`, `_isLapsed`, `_isExpired`), `lib/restaurant/pages/order_status_dialogs.dart`, `lib/shared/models/order.dart`, `test/orders_page_test.dart`, `lib/dev/demo.dart` (shows the restaurant app in a narrow split pane, so it will show tabs).

## Goal

Plain `StatefulWidget` and `LayoutBuilder`, no new dependency, no new state class. The staff actions, dialogs, busy set, chime and snackbar logic in `_OrdersPageState` stay as they are; only `build` splits the list in two and the card is reused unchanged.

1. **Layout.** `LayoutBuilder` on the body width: at or above `kTwoColumnMinWidth` (default 720 dp, one named constant, D3) show two columns side by side (left flex 3, right flex 2, each its own scrolling `ListView`, a header with the column name and count). Below it show a `TabBar` (in `AppBar.bottom`) and a `TabBarView` with the same two lists, via `DefaultTabController`. It is the width that decides, not the device.
2. **Left list** (`ordersColumnHandled`): orders that are `preparing`, `paid` (a cash order may be `paid` too since the owner's 2026-12-30 answer; same list, same rank), `finished`, `cancelled`, plus an order that is lapsed or expired (shown cancelled, D5). **Order (owner, 2026-12-30): payment time first, newest first** (`sortTime`, which is `paymentFinishedAt` and falls back to `placedAt` when it is null; with D1 = "use `placedAt`" it is `placedAt`), **then by status rank as the tie-break: `preparing` -> `paid` -> `finished` -> `cancelled`.** `paid` is its own rank between `preparing` and `finished` (the earlier text grouped it with `preparing`); a lapsed or expired card ranks as `cancelled`. Final tie-break after that: the order id, so the list is stable. Note for the executor and owner: `sortTime` has millisecond precision, so two orders rarely share it and the status rank rarely decides anything; this is the literal reading of the owner's words (time primary), not "status group first". One pure function `splitOrders(orders, now)` returning the two lists, in the same file or a small sibling file, unit tested.
3. **Right list** (`ordersColumnWaiting`): `awaiting_payment` orders that are not lapsed (every new cash order now starts here, see `orders-cash-awaiting-payment-clients`), newest placed first. The existing card is used as is by this card; its waiting-card buttons ("Đã nhận thanh toán", "Hủy đơn này" and the secondary payment-method switch, big, with the popups) come from `restaurant-confirm-payment-popup`, which is blocked by this card.
4. **Count** next to the column header and the tab label: a circle in `Colors.red` (D6) with the number in `Theme.of(context).scaffoldBackgroundColor`, hidden at 0, `99+` above 99, with `ordersWaitingCountSemantics` as its semantics label. The number is the length of the right list, so it drops when an order leaves it by any route (D7), not on a timer or a poll. **A payment-method switch does not change it:** every switch ends in `awaiting_payment` (D13, and the new cash -> static switch keeps the status), so the order stays in the right list.
5. **Snackbar.** The existing code already shows a snackbar and plays the chime for every new id that arrives `awaiting_payment` (` — chờ chuyển khoản`). Do **not** add a second one. Requirement 4 is met by keeping that and proving it by test, including the phone layout while the left tab is open. If several arrive in one update, today only the last text stays visible (each replaces the one before); keep that unless D8 says otherwise. No button on the snackbar (D9: none). A method switch of an order already on screen must not ring or show a snackbar (the id was seen before).
6. **AppBar badge** (bell) stays unchanged (D11), so the old tests and the staff's habit keep working.
7. Empty states per column (`ordersHandledEmpty`, `ordersWaitingEmpty`); the existing whole-screen `ordersEmpty` shows only when both lists are empty.
8. Tab selection and each list's scroll position survive a rebuild (repository change); a new waiting order does not switch the tab on its own.

## Non-goals

Backend or contract changes, a second chime, per-column filters, paging, a router, state management changes, changing the card's buttons or dialogs (that is `restaurant-confirm-payment-popup`), removing the bell badge.

## Tests written with the change (`test/orders_page_test.dart` plus a small `splitOrders` test)

- `splitOrders`: each status lands in the right list (a cash `paid` order too); a lapsed `awaiting_payment` goes left and out of the count; old orders with no `paymentFinishedAt` fall back to `placedAt`.
- Sort (owner, 2026-12-30): a newer payment time ranks above an older one whatever the status (for example a `finished` paid at 12:05 above a `preparing` paid at 12:00); with equal times the order is `preparing`, `paid`, `finished`, `cancelled`; a lapsed card ties as `cancelled`; equal time and status falls back to id, deterministically.
- At 1000 x 800: two columns, both lists visible, count circle on the right header, colours are red and the scaffold background.
- At 400 x 800: tabs; the waiting card is not visible until the second tab is tapped; the count shows on the second tab.
- A new `awaiting_payment` order arriving (a) in the two-column layout and (b) while the first tab is open: one chime, one snackbar, count goes up.
- Count drops to 0 and the circle disappears after staff move the order to `preparing` (fake client), and also after a cancel (D7). An order whose method changes but stays `awaiting_payment` keeps the count, rings nothing. (Until the popup card runs, these use the buttons the card has at that time; the popup card then updates these tests to its buttons.)
- Existing tests still pass; the default test surface is 800 x 600, so tests that built a single list now run in two columns, and tests at phone width that look for a waiting card must tap the second tab first. Adjust those tests, not the behaviour.
- No overflow at 360 px, text scale 2.0, in tabs, and at 720 px two-column.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above, including the time-then-status sort | `make test` (gate) |
| Gates, no import across apps | `make analyze`, `make format-check`, `make boundaries` (gates) |
| One snackbar path, one card, no new dependency, no new state class | `code-reviewer` (review) |
| Looks right on a real tablet and phone; the chime and snackbar are noticed in the shop | owner acceptance, "unverified" until done |

## Open owner decisions (defaults used if unanswered)

- **D4 (settled by the owner, 2026-12-30):** time first, then status preparing -> paid -> finished -> cancelled. Open follow-up: because times rarely tie, the status order rarely shows. If the owner actually wants cards grouped by status (all `preparing` together, then `paid` ...), say so; that is a different sort and this card changes.
- **Waiting-card buttons and dialogs:** see `restaurant-confirm-payment-popup`.
- **D1, D3, D5 to D9, D11:** as in the earlier round of this card (defaults stay).
