---
task: menu-db3-backend-pricing
status: passed
p0: 0
p1: 0
---

# Review: menu-db3-backend-pricing (code-reviewer)

**Not archived yet.** `make check` exits 2 because `make analyze` stops on 37 `deprecated_member_use` infos that were there before this change (local Flutter 3.50.1, untouched `.dart` files). The owner's waiver covered `public-site-contract` only. Archive once the owner waives this card too, or once `make check` is green.

## Changed paths

- `backend/lib/orders_api.dart`:
  - `_priceFromMenu`;
  - the four 409 constants;
  - the transfer-total check, now on menu prices;
  - the id-required checks;
  - `_wholeIfPossible`.
- `backend/test/orders_menu_pricing_test.dart` (new).
- Fixture updates in 11 test files. Each one is listed with its reason in the implementation report:
  - most gained a menu `id`;
  - the tests that needed a 0 or a fractional price now set it on the menu row;
  - the `orders_api_test` lines were renamed to menu items.

## Gates

`scratchpad` is `/tmp/claude-1001/s/404615476122/scratchpad/`.

**First candidate**

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `scratchpad/db3-backend-analyze.log` |
| `make backend-test` | 0 (+1040; baseline +1010) | `scratchpad/db3-backend-test.log` |
| `make format-check` | 0 | `scratchpad/db3-format-check.log` |
| `make boundaries` | 0 | `scratchpad/db3-boundaries.log` |

**Final candidate (after the P2 test fixes)**

| Command | Exit | Log |
|---|---|---|
| `make backend-analyze` | 0 | `scratchpad/db3-final-backend-analyze.log` |
| `make backend-test` | 0 (+1042) | `scratchpad/db3-final-backend-test.log` |
| `make format-check` | 0 | `scratchpad/db3-final-format-check.log` |
| `make boundaries` | 0 | `scratchpad/db3-final-boundaries.log` |
| `make test` | 0 (+1021) | `scratchpad/db3-final-test.log` |
| `make check` | **2** (stops at `analyze`: the same 37 pre-existing infos) | `scratchpad/db3-final-check.log` |

## Findings, first round: P0 0, P1 0, P2 3, all fixed

- **P2-1:** the "old shape" test no longer stored a row without an id. **Fixed:** `oldItems` in `orders_api_test.dart` is now a literal with no `id`.
- **P2-2:** no test checked the SSE event. **Fixed:** the new test "the stream event carries the menu-priced order" subscribes to `/orders/stream` and checks that the event has the menu price, name and topping price.
- **P2-3:** no test sent a hostile id to the new lookup. **Fixed:** an item id like `x'); DROP TABLE menu_items;--` gets 409 "Unknown menu item", the body never echoes it, `menu_items` is intact, and nothing is stored.

## Checked and passed

- The check order matches the `CLAUDE.md` "full check order" for the parts this card owns.
- No `await` between the lookup and the insert.
- The four 409 texts match `CLAUDE.md` word for word.
- The "takes toppings" rule is the same as `GET /menu`.
- No schema step, no new dependency, seed tool untouched, no Flutter code.

## Notes

- `Cache-Control: no-store` on the `POST` reply is still to come: it belongs to `order-key-backend`.
- Menu prices above 1,000,000 can only come from a hand edit, and are stored as they are.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
