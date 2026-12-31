---
task: orders-cash-awaiting-payment-clients
status: passed
p0: 0
p1: 0
---

# Review: orders-cash-awaiting-payment-clients

Changed: `lib/customer/pages/{cart_page,menu_page,payment_qr_page}.dart`, `lib/restaurant/pages/{orders_page,order_status_dialogs}.dart`, the `OrderStatus` doc comment in `lib/shared/models/order.dart`, the 10 `lib/shared/l10n/app_*.arb` files with the generated `app_localizations*.dart` and the l10n `README.md`, and 8 test files (`cart_page`, `menu_page`, `orders_page`, `order_status_actions`, `static_order_card`, `payment_qr_page`, `static_qr_payment_page`, `customer/my_orders`).

## Gates

| Command | Exit | When |
|---|---|---|
| `make analyze` | 0 | frozen candidate |
| `make test` (1302 tests) | 0 | frozen candidate |
| `make boundaries` | 0 | frozen candidate |
| `make format-check` | 0 | frozen candidate |
| `make -j6 --output-sync=target check` (every gate, run in parallel; 1302 app tests, 1205 backend tests) | 0 | final candidate, after the P2-1 test fix |

## Findings

Round 1 (code-reviewer): P0 0, P1 0, P2 3.

- P2-1: `test/customer/my_orders_test.dart` no longer checked the status after a switch to cash. **Fixed after the review:** it now checks `awaiting_payment` as well as the method. This is the only change since the reviewed candidate (two added test lines), so there was no re-review.
- P2-2: the payment pages show an unpaid cash order as "Đơn của bạn sẽ được thanh toán bằng tiền mặt." with a check mark, and don't say that the shop still has to confirm the cash. That text and view were there before this card, and the text is still true. **Deferred, follow-up for the owner:** reword `customerPayCashOrder` in all 10 languages, or use a neutral icon while the order is unpaid.
- P2-3: an unpaid cash order that was already there when the page opened rings once when it is confirmed, also when this device confirms it. This is the rule in `CLAUDE.md` ("Notifications"), as for transfers. No change; it belongs to the open owner question about when the chime should ring.

No security review: the change touches no endpoint, JSON parsing, network exposure, dependency or agent permission.

## Decisions made during the work

- **`customerOrderPlaced` was replaced by a new key, `customerCashOrderPlaced`,** in all 10 files. Only the cash thank-you used the old key, so keeping it would leave an unused string.
- **"Đã nhận tiền mặt" sends at once, with no dialog,** because `CLAUDE.md` asks for a confirmation only for moves to `paid`, `finished` and `cancelled`.
- **A new order first seen as `preparing` still rings.** Another device may have confirmed it before this page saw it.
- **Fake `switch-to-cash` replies in the tests now answer `awaiting_payment`,** as the backend does.

## Unverified (owner acceptance)

- The wording: the two `vi` texts are drafts, and the other 9 languages are machine or agent drafts.
- The real flow on a tablet and a phone, and the sound of the chime.
