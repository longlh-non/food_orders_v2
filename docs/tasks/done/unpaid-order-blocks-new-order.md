---
executor: task-executor
scopes: [customer, shared, docs]
workKinds: [flutter, documentation]
blockedBy: []
---

# Customer app: no new order while a transfer order is still unpaid

Owner's request (2026-12-31): "Require the customer to pay for the order before start a new one".

**Before starting:**
- Owner decisions: all settled on 2026-12-31, see below.
- `CLAUDE.md`: the owner approved, on 2026-12-31 and for this task only, adding the rule and its limits (requirement 5), nothing else in that file.
- Merge PR #13 (`feat/first-visit-language`) first: it edits the same docs (`CLAUDE.md`, `docs/decisions.md`, `docs/runbook-local.md`).
- Don't run at the same time as `menu-names-customer-display` or `icons-shared-list` (same `cart_page.dart`). Either order works.

## The rule

A customer can't place an order while this browser has a **transfer** order (`bank_transfer_static` or the old `bank_transfer`) in `awaiting_payment`. Unpaid cash orders never block, because customers may eat first and pay cash at the end. The new order is blocked whichever method it uses. The menu and the cart keep working; only sending the order is blocked.

"Paid" here means **staff confirmed it**. The app can't see money arrive, so a customer who has already paid stays blocked until staff tap "Đã nhận thanh toán".

| The other order is | New order |
|---|---|
| transfer, `awaiting_payment` (also when staff moved it back there) | blocked |
| cash, `awaiting_payment` | allowed |
| `preparing`, `paid`, `finished` | allowed |
| `cancelled` by staff or by the payment expiry, also inside the 15-minute renew window | allowed |
| unpaid, switched from transfer to cash (by the customer or staff) | allowed |
| unpaid, switched from cash to transfer by staff | blocked |
| not known to this browser (no key, cleared storage, private window, other phone) | allowed |

## Owner decisions

UB1, UB5, UB6 and UB7 were answered on 2026-12-31. UB2, UB3 and UB4 were presented as part of the recommended design and the owner raised no objection.

| Id | Question | Decision |
|---|---|---|
| UB1 | Does the rule cover cash too? | No, transfer only |
| UB2 | Block placing the order, or already adding to the cart? | Placing only |
| UB3 | Enforce in the app only, or on the server too? (see "Why the app only") | App only |
| UB4 | If the app can't check the earlier orders (network error)? | Use what it last knew. If it knows nothing, let the order through: a failed check should not stop sales |
| UB5 | Can customers cancel their own unpaid order? | No, they ask staff |
| UB6 | Is one unpaid transfer order at a time fine for a group sharing a phone? | Yes |
| UB7 | The Vietnamese text of the notice (requirement 3) | Accepted as written. The button text "Mở trang thanh toán" was not shown to the owner: agent draft |

## Why the app only

The server doesn't know who a customer is; it only knows order keys. A server check would mean the app sends its keys with `POST /orders` and the server refuses if one of those orders is unpaid. Anyone can get round that by leaving the keys out, just as they can get round the app check with a private window. So it adds little: it closes the rare case of two tabs sending at the same moment. It would cost a contract change, a security review, a backend release, and a new status code (409 already means "the menu changed" to the cart).

The check just before sending (requirement 2) already covers an old screen and a second tab in normal use.

## Requirements

1. **`MyOrders`:**
   - `unpaidTransferOrders`: the known transfer orders in `awaiting_payment`, oldest first.
   - A method for the check before sending. It picks up keys another tab has stored since, asks `GET /my-orders` once, and never throws. It gives up waiting after 5 seconds; a later answer is still merged. With no stored keys it sends no request, so a first order is not slowed down. If keys were picked up, the live stream must follow them too, with no leaked subscription or timer.
2. **`cart_page.dart`, blocking:**
   - The page also listens to `MyOrders`. While an unpaid transfer order is known, "Thanh toán" is disabled and the notice (requirement 3) is directly above it.
   - After the confirmation screen and before `POST /orders`, run the check. The button shows its spinner from the start of the check, so a second tap does nothing. If an unpaid transfer order turns up, send nothing, keep the cart, name and method, and scroll the notice into view.
   - The order sent is the one the customer confirmed: take it from the cart before the check starts. If the customer leaves the page during the check, the order is still sent unless it is blocked, as today for a request on its way.
   - When staff confirm or cancel the order, or it is switched to cash, the notice disappears and the button works again, without a reload.
   - The order just placed must not make the notice flash while the page closes.
   - The handling of 409, 429 and 503 stays as it is. A blocked order is never sent, so it uses up no rate limit.
3. **The notice:**
   - Text (`customerUnpaidBlocksOrder`): "Bạn có đơn đang chờ thanh toán. Bạn có thể đặt đơn mới sau khi quán xác nhận đã nhận tiền. Nếu bạn đã trả tiền hoặc muốn hủy đơn đó, hãy báo với quán."
   - One row per unpaid transfer order: `#` and the last 4 characters of its id, and the total with `formatVnd`.
   - Each row has a button (`customerUnpaidOpenPayment`, "Mở trang thanh toán") opens that order's payment page on top of the cart, so going back returns to a full cart. Use the same choice of page as the menu banner.
   - Theme colours and text styles, and a live region so screen readers announce it.
4. **Texts:** the 2 keys in all 10 ARB files, with the regenerated files. Note in `lib/shared/l10n/README.md` that the `vi` notice is accepted by the owner, the `vi` button is a draft, and the other 9 languages are unverified drafts.
5. **Docs:**
   - `CLAUDE.md`: the rule under "Notifications" (customer side), and one "Known limitations" bullet with the limits below.
   - `docs/runbook-local.md` 4f: what the customer sees, and what staff do: confirm payments promptly, and clear the waiting column at the end of the day.
   - `docs/decisions.md`: the decisions UB1 to UB7.

## Limits to write down

- It is a reminder for honest customers, not protection. Cleared storage, a private window or another phone gets round it, and so does calling the API directly.
- The customer can switch the unpaid transfer to cash on its payment page, which unblocks them without paying. Staff then collect the cash. This follows from UB1.
- An unpaid no-amount transfer order never expires. If staff forget it, that browser stays blocked, even days later, until staff confirm or cancel it, or it is switched to cash.
- If the reply to an order is lost, the phone never learns about that order and isn't blocked by it.
- Two tabs sending at the same moment, or leaving the cart while an order is being sent and sending again, can still make two unpaid orders.

## Non-goals

No change to the backend, the HTTP contract, the restaurant app or the Caddyfiles. No customer cancel, no new dependency.

## Tests

- **Rule:** one test per row of the table in "The rule", where the browser knows the order.
- **Check before sending:** an unpaid order found by the check, a key stored by another tab, a failed check with and without a last known unpaid order, a check that never answers (5 seconds, then sent), and no stored keys (no request).
- **Blocked:** no `POST` is sent; cart, name and method are kept.
- **Unblocking live:** the order becomes `preparing`, then `cancelled`, in an open cart; also a switch from transfer to cash (unblocks) and from cash to transfer (blocks).
- **Taps and leaving:** a double tap sends one order; leaving during the check still sends it; changing the cart during the check doesn't change what is sent.
- **Notice:** an unpaid cash order alone shows no notice; the button opens the right page for each kind of transfer and going back keeps the cart; two unpaid transfers show two rows, and a cash order beside them isn't listed; it is a live region.
- **Layout:** 360 px at text x1.0 and x2.0 in all 10 languages, no overflow.
- **Cleanup:** the page removes its listener, and the store leaves no timer or stream behind.
- The existing cart and `MyOrders` tests still pass. If one places a second order while a transfer is unpaid, change its setup and say so in the review.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| The rule table holds, and nothing is sent while blocked | rule and blocked tests |
| An old screen or a second tab is caught before sending | check tests |
| A failed or hanging check never leaves the cart stuck | check tests |
| The cart unblocks by itself when staff act | live unblocking tests |
| The customer can reach the payment page and come back to a full cart | notice tests |
| Nothing overflows at 360 px with text x2.0 | layout tests |
| Both texts are in all 10 languages | `test/shared/arb_completeness_test.dart` |
| All gates pass | `make check`, exit code 0 in the review report |
| On a real phone: order by transfer, get blocked, staff confirm, order again | owner; unverified until then |
| Vietnamese button text accepted | owner |

## Release

Only the customer web build changes. The backend needs no restart or backup. A tab opened before the release doesn't have the rule until it is reloaded. Before the release, staff should confirm or cancel old transfer orders still in the waiting column, or those customers are blocked at once.
