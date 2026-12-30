---
task: orders-split-restaurant-layout
status: passed
p0: 0
p1: 0
---

# Review: orders-split-restaurant-layout

Changed: `lib/restaurant/pages/orders_page.dart`; new `test/orders_layout_test.dart` and `test/helpers/orders_page.dart`; adapted `test/orders_page_test.dart`, `test/order_status_actions_test.dart`, `test/static_order_card_test.dart` and `test/staff_login_test.dart`.

## Gates

| Command | Exit | When |
|---|---|---|
| `make analyze` | 0 | frozen candidate |
| `make test` (1328 tests) | 0 | frozen candidate |
| `make boundaries` | 0 | frozen candidate |
| `make format-check` | 0 | frozen candidate |
| `make -j6 --output-sync=target check` (every gate, run in parallel; 1328 app tests, 1205 backend tests) | 0 | frozen candidate, and again on the final one |

## Findings

Round 1 (code-reviewer): P0 0, P1 0, P2 5. No fix round was needed.

- P2-1: with larger phone text the second tab's name is cut off. Confirmed in a rendering with the real font: at 360 px it fits at normal text size, and at 1.3x it reads "Chờ xác nhận thanh…". The count stays visible. **Deferred, follow-up for the owner:** a shorter tab name, or three lines (a taller tab bar).
- P2-2: an unclear doc comment. **Fixed after the review.** With one outdated line in `lib/shared/l10n/README.md` (it said no widget uses the new texts), these are the only changes since the reviewed candidate, so there was no re-review.
- P2-3: could `expiredUnpaid` be true for an order that is still `awaiting_payment`? No: its definition in `lib/shared/models/order.dart` requires `cancelled`. No change.
- P2-4: the cards have no keys. `_OrderCard` is a `StatelessWidget`, so it keeps no state that could end up on another order. No change.
- P2-5: the `deprecated_member_use` ignore lines in the two new test files are the repo's existing pattern. No change.

Also noted by the executor: the count's colours (red with the page's cream, D6) have a contrast of about 3:1. That is under the usual 4.5:1 for small text. The full sentence is there for screen readers. For the owner, if the number is hard to read in the shop.

No security review: the change touches no endpoint, parsing, network exposure, dependency or agent permission.

## Decisions made during the work

- **The new tests are in their own file**, `test/orders_layout_test.dart`, because `orders_page_test.dart` is already over 1000 lines.
- **The last tie-break puts the higher id first**, in both lists. Ids are timestamps, so this is newest first, like the rest of the sort.
- **With no orders at all, a narrow screen shows no tabs**, only the existing message. The chosen tab is remembered.
- **Tab names may take two lines**, because "Chờ xác nhận thanh toán" doesn't fit half a phone's width on one.
- **"99+" stretches the circle a little;** one or two digits give a real circle.
- **The bell badge tests now look for the number inside the bell**, because the red circle can show the same number.

## Unverified (owner acceptance)

- The look on a real tablet and phone. It was only rendered in a test, with the real font, at 360, 720 and 1024 px.
- Whether the chime and the snackbar are noticed in the shop.
