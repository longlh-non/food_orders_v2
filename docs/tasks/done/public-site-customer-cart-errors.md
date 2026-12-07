---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: [menu-db3-backend-pricing, order-abuse-limits-backend, public-site-l10n-strings, order-privacy-customer-pages]
---

# Customer cart: say why an order was refused (menu changed, too many orders, transfer busy)

Planned 2026-12-04. Contract in `public-site-contract` (PS-3, PS-13, PS-15). Runs after `order-privacy-customer-pages` because both edit `cart_page.dart`. No security review needed (UI only; no new endpoint or parsing), the reviewer may still ask for one.

## Sources

`lib/customer/pages/cart_page.dart` (`_placeOrder`, `_failed`, the failure line), `lib/customer/state/menu_state.dart` (`load()`), `lib/customer/state/cart.dart` (`refreshItems`), `lib/customer/pages/menu_page.dart` (`_onMenuChanged` already tells the customer about removed / repriced cart lines after a menu reload), `OrderRequestException.statusCode`, the new l10n keys from `public-site-l10n-strings`.

## Goal

In `_placeOrder`, by `statusCode` of the `OrderRequestException`:

- **409** (PS-3): show `customerOrderMenuChanged` and call `MenuState.instance.load()` so the cart refreshes (the existing menu-change snackbar then says what was removed or repriced). Keep the cart and the name.
- **429**: show `customerOrderTooMany`. Keep the cart.
- **503 for a `bank_transfer_static` order** (the static cap, or "not set up"): show `customerTransferBusy`, keep the cart, preselect cash. Do not parse the body text.
- Anything else: today's generic failure line.

The texts appear where today's failure line appears (scrolled into view as now). After a successful order the payment page and totals come from the server copy (menu prices).

## Non-goals

New texts (l10n card), backend, the payment pages.

## Tests written with the change

Widget tests with a `MockClient`: 409 -> menu-changed text and one menu reload; 429 -> too-many text; 503 on a static order -> busy text and cash selected; 500 -> the generic line; the cart and name are kept in every case.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check` exit 0 |
| Texts read well on a phone at large text size | owner acceptance, "unverified" until done |

## Owner decision PAYUI14 (2026-12-06): say what changed

The owner asked: "no note, if the showing on page and the final price is different, tell the user what make it different" (recorded on `checkout-payment-method-picker` and `checkout-confirm-page`). For this card: when the cart gets a 409 "menu changed" answer (unknown or sold-out item, a topping that is no longer allowed), the message must say **what** changed where the app can tell it by comparing the cart with the freshly loaded menu (for example "Xôi thịt đã hết", "giá Xôi thịt đổi từ 25.000 → 27.000 VNĐ", "Thêm chả không còn"), not only "please check your order". If the app cannot tell, it keeps the generic text. Add the strings in all 10 ARB files (vi draft) and tests for each kind of change.

## Follow-ups from the `order-privacy-customer-pages` review (2026-12-06)

This card edits the cart and `MyOrders.placeOrder`, so these go here:
- **`placeOrder` must not wait on a hung `GET /my-orders`** (code P2-3, `my_orders.dart:280`): it awaits `start()`, which awaits the first load, and the client has no request timeout. For a returning customer, a hung load leaves the cart stuck in "placing". Read the stored pairs synchronously before the POST and let the load continue in the background, or add a timeout.
- **Test the new "key stored, order not loaded" view** on both payment pages (spinner, text, Menu button), and add it and the not-found text to the 360 px / x2.0 scale loops (code P2-1).
- **Optional:** a "Thử lại" button or a timeout text on that spinner, and clear the sticky `_notFoundHere` flag when the order changes (code P2-2, security P2).
