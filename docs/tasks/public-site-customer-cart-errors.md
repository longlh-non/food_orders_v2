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
