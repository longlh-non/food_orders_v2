---
executor: task-executor
scopes: [customer, docs]
workKinds: [flutter, documentation]
blockedBy: [menu-names-backend-translations]
---

# Customer app: show menu names in the chosen language

Last of three cards. The decisions MI1 to MI8 are in `menu-names-translation-table`.

**Needs the owner's approval in this task:** edits to `CLAUDE.md`.

**Overlap:** `first-visit-language-prompt` also edits `CLAUDE.md` "Languages" (another bullet), `docs/decisions.md` and `docs/runbook-local.md`. The code files don't overlap, so neither card blocks the other; don't run them at the same time.

## Goal

When a customer changes the language, dish, drink and topping names change with it, at once and without reloading the menu. The Vietnamese name appears under the translated one, so the customer and staff can point at the same dish. A name with no translation shows in Vietnamese.

## Requirements

1. **Look the name up when drawing**, with `item.nameFor(l10n.localeName)` (same for toppings). Never store the translated name in the menu state or the cart, or it would stay in the old language after a switch.
2. **Places to change:**
   - `menu_page.dart`: tile name, picture label for screen readers, "+" tooltip, "added" message (dish and drinks);
   - `add_food_dialog.dart`: title, topping rows, dish price line, drink rows;
   - the cart's dish list (`cart_page.dart`; after `menu-cart-button-top-right` the shared `cart_lines.dart`, also used by the slide-up panel): line name, edit icon label, toppings;
   - the order summary bar at the bottom of the menu (from `menu-cart-button-top-right`): dish and topping names, translated only, because it has 2 lines at most;
   - `checkout_confirm_page.dart`: line name, toppings;
   - `menu_changes.dart`: `MenuChange` keeps the translations next to `name`, and `text(l10n)` picks the language. What counts as the same change stays as it is.
3. **Stay Vietnamese (MI2):** `Cart.toOrderItems()` keeps sending `name`, and `static_transfer_note.dart` is not touched. Add a short comment in `toOrderItems()` saying why.
4. **Vietnamese name under the translation, on every customer screen that shows a menu name** (owner, 2026-12-31, MI3 and MI3a). One smaller line each time:
   - **Menu tile:** under the name, cut with "..." if too long.
   - **Dish dialog:** under the title, and under each topping and drink row. The dish price line doesn't repeat it, because the title just above has it.
   - **Cart and confirmation screen:** one line per order line, which may wrap, with the Vietnamese dish name and its toppings in brackets, e.g. "Xôi thịt (Thêm chả)".
   - **Agent default:** tooltips, screen-reader labels and passing messages ("added", the list after a 409) use the translated name only. They are read once and would get twice as long.
   - **Show a name once:** no second line when the shown text equals the Vietnamese name. That covers Vietnamese as the chosen language, a missing translation, and an identical one (a brand such as "Lavie"). In the cart and on the confirmation screen the line appears if the dish or any of its toppings differs.
   - The line has no label, so no new ARB string.
5. **Layout at 360 px:**
   - The tile shows the translated name on at most 2 lines, as today, plus the Vietnamese line. Similar dishes whose translations are cut short are still told apart by that line.
   - At text x2.0 the current tile is probably a few pixels too low for the extra line. Raise the grid's height formula by the measured shortfall only, and only when the language isn't Vietnamese, so the Vietnamese menu looks exactly as it does now. All tiles in a grid keep the same height, with or without the second line.
   - The dish dialog gets longer; it must still scroll, with its buttons reachable.
   - Nothing may overflow at text x2.0. The full translated name is still in the tooltip and the cart.
   - The Vietnamese line must stay readable: use a theme text style and colour, and check it on a sold-out (dimmed) tile too.
6. **Docs:** in `CLAUDE.md` "Languages", take menu names out of "Not translated"; say that translations are in the database, fall back to Vietnamese, are unverified, that the Vietnamese name is shown under a translated one on every customer screen, and that descriptions and all staff-side texts stay Vietnamese. Correct the "Not translated, on purpose" paragraph in `docs/runbook-local.md` the same way.

## Tests

- With the menu on screen, switching `vi` to `en` to `ja` changes the tile names with no new menu request.
- The dialog, cart, confirmation screen, "added" message and the after-409 change list use the chosen language, toppings included. An item already in the cart follows a language switch.
- An order placed in English sends the Vietnamese names.
- Tile: both names for a translated item; the name exactly once in `vi`, with no translation, and with an identical translation; the second line disappears when switching back to `vi`.
- Dialog: the Vietnamese name under the title and under topping and drink rows, each only when it differs.
- Cart and confirmation screen: the Vietnamese line for a translated dish, and for an untranslated dish with a translated topping; none when nothing differs.
- 360 px at text x1.0 and x2.0, no overflow on the menu, dialog, cart and confirmation screens, using the longest name per language from `docs/menu-name-translations.md`. On the menu, include a long Vietnamese name, a sold-out item and a grid mixing one-name and two-name tiles.
- In `vi`, the tile height is unchanged at x1.0 and x2.0.

Widget tests may draw with a substitute font whose letters are wider than real ones, so they prove "no overflow", not where a name is cut on a phone.

## Non-goals

No restaurant app change (MI5), no change to models, API or backend, no search or sorting by translated name.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Every place in requirement 2 follows the language | widget tests; reviewer searches `lib/customer/` for remaining `.name` uses |
| The Vietnamese name is under the translation on the tile, dialog, cart and confirmation screen, and never repeated | the tests for those four screens |
| Orders and the transfer note stay Vietnamese | the order test; `static_transfer_note.dart` unchanged |
| Nothing overflows at 360 px with text x2.0, and the Vietnamese menu keeps its size | the 360 px and tile height tests |
| All gates pass | `make check`, exit code 0 in the review report |
| Both names are readable on a real phone, and Lao, Russian, Chinese, Japanese and Korean names draw correctly | owner; unverified until then |
