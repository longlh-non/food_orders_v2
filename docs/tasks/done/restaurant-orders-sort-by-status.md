---
executor: task-executor
scopes: [restaurant, docs]
workKinds: [flutter, documentation, quality-gate]
blockedBy: []
---

# Restaurant: sort the taken orders by status, then oldest payment first

## Sources

- Owner, 2026-12-31, verbatim: "Please sort the orders by the status first: preparing -> paid -> finished -> cancelled then sort by payment received time (first come first serve which mean the first come should come on the top -> tell me if this is descending or ascending)".
- Answer to the owner's question: **ascending** (earliest time at the top, latest at the bottom). Today's list is descending.
- `splitOrders` in `lib/restaurant/pages/orders_page.dart`; `Order.sortTime` in `lib/shared/models/order.dart` (read only); `test/orders_layout_test.dart`.
- This replaces decision D4 of 2026-12-30 (payment time first, newest on top; status only broke ties), recorded in `docs/tasks/done/orders-split-restaurant-layout.md`. That card is history: don't edit it.

## Goal

The left list ("Đơn đã nhận": the left column, or the first tab on a phone) shows all `preparing` orders, then `paid`, then `finished`, then `cancelled`. Inside each group, the order paid first is on top.

## Non-goals

No change to the right list ("Chờ xác nhận thanh toán"), the API, backend, `Order` model, strings, cards, buttons, chime or badge. No group headings, filters or sort setting. No new dependency.

## Requirements

1. In `splitOrders`, compare `handled` orders by, in this sequence:
   1. the existing `rank`, ascending (preparing, paid, finished, cancelled). A lapsed unpaid order keeps ranking as cancelled;
   2. `sortTime`, **ascending**;
   3. `id`, **ascending** (ids are timestamps, so this matches the time direction). It keeps equal orders from swapping places between rebuilds.
2. Keep `compareTo` for times, never `==`: `paymentFinishedAt` is UTC and `placedAt` can be local. `compareTo` compares the moment itself.
3. Keep `sortTime` as the only source of the time. It falls back to `placedAt` (the customer's phone clock) when there is no payment time: orders paid before schema step 14, and unpaid orders that were cancelled or lapsed.
4. Leave the `waiting` sort as it is: `placedAt` newest first, then `id` descending.
5. Update the doc comment of `splitOrders` to the new order. The nearby `compareTo` comment stays true.
6. Add one row to `docs/decisions.md`, after the last 2026-12-30 row: the new order, that it supersedes D4 of 2026-12-30 (name the archived card, because D4 has no row of its own there), and the owner's answers below.

`CLAUDE.md` needs no edit: it doesn't state this list's order (it only says the apps fall back to `placedAt` for sorting, which stays true). If an edit turns out to be needed, ask the owner first.

## Tests written with the change

In `test/orders_layout_test.dart`, group `splitOrders`:

| Existing test | Change |
|---|---|
| "handled: the newest payment first, whatever the status" | Replace: status wins over time. Give a `finished` order an **earlier** payment than a `preparing` one; `preparing` is still first. Cover all four groups. |
| "handled: without a payment time the placed time counts" | Expected order becomes `earlier`, `old`, `later`. |
| "handled: equal times go by status, ..." | Expected ids become `5, 6, 4, 3, 1, 2`, for both input directions. Rename to fit. |
| "the same moment in UTC and in local time is a tie" | It would still pass but prove nothing, because status now decides first. Give both orders the **same status** so the id decides, and check both input directions. |
| "waiting: the newest placed first, then by id" | Unchanged; it guards requirement 4. |

Add:

- A lapsed order and a cancelled order with different times sort together by time, oldest first.
- A widget test: with two `preparing` orders, marking the top one as served moves its card below the other one.

No other existing test was found to depend on the old order; the full `make test` run decides.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| The left list follows requirement 1; the right list is unchanged | `make test` |
| Format, analysis, import boundaries | `make check` before archiving |
| Doc comment and the `docs/decisions.md` row match the behaviour | `code-reviewer` |
| The order suits the kitchen on the real tablet and phone | owner; "unverified" until done |

## What staff will notice

- A newly confirmed order joins the **bottom** of the `preparing` group, so on a busy day it may be below the visible part of the list. The chime rings when an order arrives unpaid, not again on confirmation.
- `paid` orders are also still to be cooked, but they sit below **every** `preparing` order, even one paid later. First come, first served holds inside each group, not across the two. This is what the owner asked for.
- A served order takes its place in the `finished` group by **payment** time, not by when it was served.

## Owner answers (2026-12-31)

1. **`finished` and `cancelled` are also oldest first: yes.** One rule for all four groups. Known effect: recent served orders are near the bottom of their group.
2. **The waiting list (unpaid orders): no change.** It stays newest first.
3. **`paid` always comes after `preparing`: yes,** as two separate groups, even when a `paid` order was paid earlier.

No open decisions are left.
