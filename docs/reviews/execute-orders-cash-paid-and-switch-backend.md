---
task: orders-cash-paid-and-switch-backend
status: passed
p0: 0
p1: 0
---

# Review: orders-cash-paid-and-switch-backend

Changed: `backend/lib/orders_api.dart`; comments only in `backend/lib/order_status_log.dart` and `backend/lib/staff_gate.dart`; `lib/shared/api/order_api_client.dart` and `lib/shared/api/order_repository.dart`. New `backend/test/staff_switch_to_static_test.dart`; adapted `order_status_log_test.dart`, `orders_payment_static_transitions_test.dart`, `orders_static_qr_test.dart`, `payment_finished_at_test.dart` and `staff_login_test.dart` in `backend/test/`, and `test/order_payment_test.dart`.

## Gates

| Command | Exit | When |
|---|---|---|
| `make -j6 --output-sync=target check` (every gate, run in parallel) | 2 | before the reviews: one old test still used cash to `paid` as its example of a 409; adapted |
| the same (1331 app tests, 1240 backend tests) | 0 | reviewed candidate, and again on the final version |

## Findings

Round 1 (code-reviewer): P0 0, P1 0, P2 1. No fix round was needed.

- P2-1: the test with two switch requests at once is refused by the state check, not by the guarded `UPDATE`. The route never awaits, so no request can get in between and that branch can't be reached in a test. **Comment added to the test.**

From the security review's notes:

- Two outdated comments (`paid` "never cash", "five" session routes). **Fixed.**
- An order stored before payment methods existed has an empty method in the database and is shown as cash. If staff move such an order back to `awaiting_payment`, the switch to transfer answers 409 and changes nothing, because the guarded write follows the contract literally (`payment_method = 'cash'`). **Deferred, follow-up:** only very old orders are affected, and changing it means changing the contract in `CLAUDE.md`.

The comment edits are the only changes since the reviewed candidate, so there was no re-review.

## Decisions made during the work

- **A malformed stored order also gets 409 on the switch,** like a total of 0: it has no payable total.
- **No separate client error for 503.** On this route a 503 always means that the static QR isn't set up, so the screen can tell from the status.
- **The 0-total rule from the contract is implemented and tested,** although the card was written before it.

## Unverified (owner acceptance)

- The new route through the real Caddy proxy: the restaurant host must reach it, the customer host must answer 404.
- No screen uses the route yet (`restaurant-confirm-payment-popup`).
