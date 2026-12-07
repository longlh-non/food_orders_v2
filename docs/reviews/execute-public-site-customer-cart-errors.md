---
task: public-site-customer-cart-errors
status: passed
p0: 0
p1: 0
---

# Review: public-site-customer-cart-errors (code-reviewer)

No security review: UI only, no new endpoint or parsing. The reviewer didn't ask for one.

## Changed paths

- `lib/customer/pages/cart_page.dart`: the cart answers by status code only (never the body): 409 shows the menu-changed text, reloads the menu once and then lists what changed; 429 the too-many text; 503 on a transfer order the busy text with cash preselected; anything else the generic line. The cart and the name are kept. An empty cart (after the menu page's reload removed a gone dish) still shows the failure block.
- `lib/customer/state/menu_changes.dart` (new): pure `menuChangesFor(cartLines, menu, toppings)` for PAYUI14: sold out or gone ("{name} đã hết"), price change ("giá {name} đổi từ {from} → {to}", with `formatVnd`), topping gone or no longer allowed ("{name} không còn").
- `lib/customer/state/menu_state.dart`: `load()` returns the running load's future instead of returning at once.
- `lib/customer/state/my_orders.dart`: `placeOrder` uses `unawaited(start())`, so a hung first `GET /my-orders` can't hold the cart.
- `lib/customer/pages/payment_qr_page.dart`, `static_qr_payment_page.dart`: the sticky "not found" flag clears when the order changes.
- `lib/shared/l10n/app_*.arb` (all 10) and the 11 generated files (additions only): `customerOrderMenuChangedDetail`, `customerChangeSoldOut`, `customerChangePrice`, `customerChangeToppingGone`; README and the Language review log row updated.
- Tests: `test/customer/cart_menu_integration_test.dart` (new, mounts `MenuPage` and `CartPage` on one `MenuState`), `test/cart_page_test.dart`, `test/customer/my_orders_test.dart`, `test/menu_state_test.dart`, `test/payment_qr_page_test.dart`, `test/static_qr_payment_page_test.dart`.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test` (+1196), `make format-check`, `make boundaries`, `make check` (first candidate) | 0 | `cerr2-*.log` |
| the same five after fix round 1 (`make test` +1199) | 0 | `cerr3-*.log` (`cerr3-check.log` is the final, backend +1166) |

## Findings

**Round 1:** P0 0, **P1 1**, P2 5.
- **P1-1 (fixed):** in the real app the menu page's listener empties the cart when a dish is gone from the menu, and the cart page then showed only "cart is empty", hiding the PAYUI14 list. No test mounted the menu page with the cart, so the gates passed. Fixed: the empty-cart branch shows the failure block above the note while the failure is "menu changed". The reviewer's first claim that a *sold-out* dish empties the cart was wrong: `Cart.refreshItems` keeps a sold-out line and removes only a dish missing from the menu or a gone topping.
- **P2-1 (fixed):** a no-op `load()` could compare with a stale menu. Now waits for the running load.
- **P2-3 (fixed, comment):** nothing before the first `await` in `_start` can throw.
- **P2-4 (fixed):** the 360 px loop checks the last detail line is on screen.
- **P2-5 (fixed):** de, ru and zh wording.
- **P2-2 (deferred):** a dish that no longer takes toppings is never cleaned from the cart, so each order gets 409 until the customer removes the topping. Old `Cart.refreshItems` behaviour. **Follow-up:** make `refreshItems` also drop or strip toppings on a dish whose `allowToppings` is false.

**Re-review 1:** P0 0, P1 0, P2 3 (deferred). The reviewer traced the real flow and confirmed P1-1 is fixed.
- **P2-A:** the integration test covers a dish gone from the menu, not the "topping gone empties the cart" case (same code path). Optional extra test.
- **P2-B:** if a listener throws inside `notifyListeners` in `MenuState._fetch`'s `finally`, the chained future carries an unhandled error. Unlikely (the listeners are the menu page's own). Fix: append `.catchError((_) {})` or wrap the notify.
- **P2-C:** the README paragraph is one over-long line. Cosmetic.

## Decisions made during the work

- **One "đã hết" line for sold out and gone,** because the owner's example lumps them together.
- **Details appear after the reload; the generic text shows until then,** and the order button isn't blocked on `MenuState.load()` (it has no timeout, so a hung load would block the cart again).
- **Details as a list under one heading,** so no fragments are joined with a separator that would be wrong in some languages. The bullet is added by the app.
- **`fr` uses `’`** to avoid ICU quoting.
- **No cap on the number of detail lines** (small carts; the list scrolls).
- **The empty-cart failure view is limited to the "menu changed" failure,** so a cart the customer emptied by hand doesn't show a stale error. The list sits above the "cart is empty" note, so the cause comes before the state.
- **`MenuState.load()` now returns the in-flight future.** Its three callers don't depend on the old immediate return. The in-flight load may predate the change behind the 409; then the generic text stays, which is still correct.
- **`placeOrder` reads the stored pairs synchronously and lets the first load run on,** not a timeout: no magic number, and the key is still stored right after the POST.
- **The menu page's count snackbar and the cart's list both show.** They complement each other (one counts, one names).
- **Tests:** the old "503 on a transfer order keeps the cart and says so" test was removed (the card changes that text) and replaced by one that checks the busy text, cash preselected, and the cart and name kept. The `menu_state_test` assertion "returns immediately" was replaced by a stronger one (still two requests; the second call stays pending until the gate opens, then sees the result).

## Unverified

- Readability of the texts on a real phone at large text size.
- The nine machine-drafted languages; the vi texts still await the owner's acceptance in the app.
