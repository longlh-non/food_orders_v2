---
executor: task-executor
scopes: [backend]
workKinds: [backend, quality-gate]
blockedBy: [public-site-contract]
securityReview: required
---

# Backend: price every order line and topping from the menu (MENU-DB3)

Planned 2026-12-04. Contract and decisions PS-1 to PS-3 in `public-site-contract`; this card implements exactly what that card wrote into CLAUDE.md ("Order rules", `POST /orders` row). Security review required: it changes the JSON parsing and the meaning of `POST /orders`.

## Sources

`backend/lib/orders_api.dart` (`POST /orders`, `_orderProblem`, `_toppingsProblem`, `_orderTotal`, the constants), `backend/lib/menu_api.dart` (how `menu_items` and `toppings` are read: `price`, `available`, `allow_toppings`, `category`), `backend/lib/database.dart` (the two tables), tests `orders_api_test.dart`, `orders_payment_*_test.dart`, `menu_*_test.dart`, `backend/bin/seed_mock_orders.dart` (inserts with raw SQL, must stay untouched), CLAUDE.md "Order rules" and Known limitations "Prices are trusted from the client".

## Goal

After the shape check (400) and before the payment-method checks, `POST /orders`:

1. Requires `id` on every line and on every topping (400, fixed text).
2. Looks every line `id` up in `menu_items` and every topping `id` in `toppings`, in the **same synchronous handler step** as the insert (no `await` between the lookup and the write, so a racing price edit can't split one order).
3. Refuses (409, one fixed text per case, never echoing an id): unknown item id; item `available = 0`; unknown topping id; any topping on an item whose `allow_toppings = 0`.
4. Builds the stored `items_json` from the menu: the line's `price` = the item's price, each topping's `price` = the topping's price, and (if PS-1 = yes) `name` = the menu name. `quantity` and the order of lines and toppings stay as sent. The same topping twice stays allowed.
5. Uses the **menu-priced** lines for the "total above 0" rule of the transfer methods, and for everything after (the QR amount already comes from the stored items).
6. The reply (and the stream event) is the stored order, so the app receives the server's prices.

The 50-line, 10-topping, quantity and length limits stay as they are. Old stored orders read back unchanged.

## Non-goals

The order key, rate limit and caps (later cards); any Flutter code (the cart error handling is `public-site-customer-cart-errors`); changing `GET /menu`; server-generated order ids; repricing stored orders.

## Tests written with the change

- Client price 1 for a 25,000 item: stored and returned at 25,000; topping prices likewise; with PS-1, a renamed line comes back with the menu name.
- Missing line `id`, missing topping `id`: 400.
- Unknown item id, sold-out item, unknown topping id, topping on a drink / snack / food with `allowToppings: false`: 409 with a fixed body that contains no request data.
- Same topping twice on one line: accepted, priced twice.
- A transfer order whose client total is above 0 but whose menu total is 0 (a 0-priced item): 400; the reverse (client sends 0, menu price above 0): accepted.
- The `payment-qr` amount of a new order equals the menu total.
- Check order: a body that is both badly shaped and sold out is 400; a sold-out `bank_transfer` order is 409, not 503.
- No `await` between lookup and insert (code review), plus a test that a `PATCH /menu/{id}` price change after the order leaves the stored order unchanged.
- Existing order, payment, export and report tests updated only where they relied on client prices (each such change named in the review).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make backend-test` exit 0 (gate) |
| Gates | `make backend-analyze`, `make format-check` exit 0 |
| No client price or name can reach storage; errors echo nothing | `security-reviewer` (review) |
| No schema step, no new dependency | `code-reviewer` (review) |

## Environment limits

None beyond the usual; all of it is unit-testable.

## Deploy note

Ships in the same backend release as the rest of this work (see the deploy order in CLAUDE.md, written by `public-site-contract`). A stale tab whose menu changed gets 409 and the generic "couldn't place your order" until `public-site-customer-cart-errors` ships.
