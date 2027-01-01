---
executor: task-executor
scopes: [customer, docs]
workKinds: [flutter, documentation]
blockedBy: [menu-descriptions-texts]
---

# Customer app: Vietnamese name first, translation below as the description

Second of two cards. Customer app only: no change to the API, the backend or the models.

**Needs the owner's approval in this task:** edits to `CLAUDE.md` and to one line of `.claude/skills/local-ops/SKILL.md`.

**Overlap:** `icons-shared-list` also edits `menu_page.dart`. Don't run them at the same time.

## Source

Owner request, 2027-01-01: "Keep Vietnamese name and add the translated description instead, make the food tile bigger so it can contain the description (for vietnamese version, keep small size, for foreign language version, make it the same size before to contain the food name with all the ingredents".

Read as TD1 option A (see `menu-descriptions-texts`): the Vietnamese name is the big one, and the translation we already have goes below it. This turns around MI3 and MI3a, where the translation is big and the Vietnamese name small. The Vietnamese `description` in the database stays hidden (TILE1).

## Changed by the owner while this card was being done (2027-01-01)

"make the image in every food tiles the same size, you should make the tile a bit higher for foreign language version". So **TD2 is now B:** a 96 px photo in every tile, about 272 px (374 px at text x2.0) in other languages, 216 and 262 px in Vietnamese. A shorter text leaves its free lines above the price. The photo sizes below 96 px, the 248 to 252 px test and the sold-out label rule further down no longer apply. The Vietnamese "no empty band" test in `test/menu_page_test.dart` changes with it: one free line is allowed.

## How much fits in a tile

Before `menu-tile-white-space`, a tile was 250 px high at text x1.0. Calculated from the code, for text x1.0:

- Fixed parts: card margin 8, photo 96, text padding 14, gap 4, price row 48 = **170 px**.
- One line of the name is about 23 px; one line of the description about 19 px.
- So 250 px leaves **80 px for text**.

| Name + description | Text | Tile with a 96 px photo | Fits in 250? |
|---|---|---|---|
| 1 + 3 lines | 79 | 249 | yes |
| 2 + 1 lines | 65 | 235 | yes |
| 2 + 2 lines | 83 | 253 | photo about 92 px |
| 2 + 3 lines | 102 | 272 | photo about 74 px |

On a 360 px phone the text is 132 px wide: roughly 15 letters of the name or 17 of the description per line (estimated from letter widths, not measured). The longest descriptions (about 42 letters) then need 3 lines. About 5 of the 25 names need 2 lines, for example "Mì tôm trứng chần" and "Nâu (Cà phê sữa)".

**So 250 px holds everything only if the photo is lower on a few tiles.** With a fixed 96 px photo, those few would lose the end of their ingredients.

At text x2.0 a description line holds only about 8 letters, so most descriptions need 4 to 6 lines. Showing all of it would make a tile of 400 px or more.

## Owner decisions

TD1 is in `menu-descriptions-texts`.

| Id | Question | Recommendation |
|---|---|---|
| TD2 | Tile size in foreign languages: (A) about 250 px as before, with the photo down to about 74 px on the few tiles that need 5 text lines, or (B) about 272 px with every photo at least 96 px? | **A.** It is the size you asked for, and no ingredients are cut. B is equally simple: only the height formula differs |
| TD3 | Text that is still too long (big text setting, a phone narrower than 360 px, a longer new dish)? | **Cut after 3 lines with "..."**. The full text is in the cart, in the dish window for foods that open one, and read out by screen readers. The other way, as many lines as needed, makes very high tiles at big text |
| TD4 | Vietnamese name first on the tile only, or everywhere? | **Everywhere both are shown:** tile, dish window (title, toppings, drinks), cart, slide-up panel and confirmation screen. A dish then has the same name on every screen |
| TD5 | Toppings and drinks too? | **Yes, the same.** "Thêm chả", below it "Extra pork roll" |
| TD6 | Places with room for one name only: order bar, "added" message, button labels, list of changes after a refused order? | **The Vietnamese name,** the big one everywhere else. Downside: a screen reader in another language pronounces it badly. The photo's label stays translated, as today |

If the owner chooses differently on TD2 to TD6, adjust the requirements and tests below before starting.

## Requirements

1. **Order of the two texts** (TD4, TD5). Big: `item.name` (or the topping's). Below, in today's small style: `nameFor(l10n.localeName)`, looked up when drawing, so it follows a language switch at once.
   - **Tile:** name 2 lines at most, description 3 lines at most, then "...".
   - **Dish window:** the title is "Add Xôi thịt" in the chosen language, with the description below; the same for topping and drink rows. Nothing is cut; the window scrolls.
   - **Cart, panel, confirmation screen:** dish name and toppings in Vietnamese. Then one line, which may wrap, with both translated: "Sticky rice with pork (Extra pork roll x2)". "Per dish" in both lines is in the customer's language.
2. **No description** when it equals the Vietnamese name: in Vietnamese, without a translation, or for a brand such as "Lavie". In a cart line it appears if the dish or any topping differs. Same rule as today.
3. **One-name places** (TD6): order bar, "added" message, "+" tooltip, edit title, the plus and minus labels and the spoken amount in the dish window, and `MenuChange.text` use the Vietnamese name inside a sentence in the chosen language. `MenuChange.translations` is then unused: remove it. The photo's `semanticLabel` doesn't change.
4. **Tile height** (TD2 A), in `_MenuTile.heightFor`:
   - Vietnamese: unchanged, 216 px at x1.0 and 262 px at x2.0.
   - Other languages: the fixed parts, **one** name line and **three** description lines: about 249 px at x1.0 and 328 px at x2.0. Measure, and put the measured numbers in the comment.
   - The photo takes what is left, as today. It is lowest with a two-line name and a three-line description: 96 px minus one name line, about 73 px at x1.0 and 50 px at x2.0.
   - The sold-out label is centred in the top 96 px today. In foreign languages centre it in that smallest photo height instead, or it can cover the name.
   - All tiles in a grid keep one height, also those without a description.
5. **Widget:** `VietnameseName` now shows the translation, so its name would be wrong. Rename it and its file, for example `TranslatedName` in `translated_name.dart`. Don't call it "description": `MenuItem.description` is another text.
6. **No other renames:** `nameTranslations` and `nameFor` stay. Renaming the JSON field would change the API for no benefit to the customer.
7. **Orders stay Vietnamese:** `Cart.toOrderItems()` and `static_transfer_note.dart` don't change.
8. **Docs:**
   - `CLAUDE.md` "Languages", bullet "Menu names (customer app only)": the Vietnamese name is the main one and the translation is below it as the description.
   - `docs/runbook-local.md`: the first sentence of 3c, and the "Not translated, on purpose" paragraph, which says the Vietnamese name is in small print.
   - `.claude/skills/local-ops/SKILL.md`, the "Translated names" bullet: the same correction.
   - `docs/decisions.md`: rows for TD2 to TD6, saying that they turn around MI3 and MI3a and that TD2 lets a photo be lower than 96 px, the smallest until now.

## Tests

**`test/customer/menu_names_language_test.dart` must change in most places,** because it expects the translation first:

- Tile: both texts are there, the Vietnamese one in `titleSmall` and above the smaller translation; the tooltip is "Add Xôi thịt" in English. A switch `vi` to `en` to `ja` to `vi` still needs no new menu request.
- "The longest names fit": use long Vietnamese names with long descriptions. Expect at most 3 description lines, and a photo of at least 96 px minus one name line instead of 96.
- Dish window, "added" message, order bar, panel, cart, confirmation screen: the texts from requirements 1 and 3.
- The list after a refused order: English sentence, Vietnamese names.
- In `longest`, French becomes "Nouilles instantanées à l'œuf au plat" (37 letters, one more than the old one).
- Must pass **unchanged:** "the Vietnamese menu keeps its tile height", "the picture label follows the language", and the names sent with an order.

**New:**

- **Nothing is cut at 360 px, text x1.0:** load the app's real fonts (`fonts/Roboto-Bold.ttf` as `test/menu_page_test.dart` does for the cart count, and `fonts/NotoSansLao-Bold.ttf`) and draw all 25 dishes and drinks of `docs/menu-name-translations.md` in en, de, es, fr, ru and lo. No name and no description may exceed its lines. If a text needs a 4th line, stop and report it: TD2 has to be looked at again.
- **Tile height** in a foreign language at x1.0: 248 to 252 px, the same with and without a description.
- **Sold-out label** inside the photo for a two-line name with a three-line description, at x1.0 and x2.0.
- No overflow at 360 px with text x3.0 in one foreign language; the existing x1.0 and x2.0 tests stay.

**Should pass unchanged,** because they use Vietnamese or items without translations: `test/menu_page_test.dart`, `test/menu_sold_out_test.dart`, `test/add_food_dialog_test.dart`, `test/cart_page_test.dart`, `test/customer_l10n_test.dart`, `test/customer/order_panel_test.dart`, `test/customer/cart_menu_integration_test.dart`, `test/shared/name_translations_test.dart`. If one fails, name it in the review with the reason.

## Non-goals

No change to the restaurant app, text sizes, number of columns or photo files. No new ARB text and no new package. The Vietnamese `description` field stays hidden.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Vietnamese name first and translation below on the tile, dish window, cart, panel and confirmation screen; never the same text twice | the changed tests for those screens |
| One-name places show the Vietnamese name | the message, bar, tooltip and change-list tests; reviewer searches `lib/customer/` for `nameFor(` |
| The Vietnamese menu looks as before | the unchanged 216 and 262 px test |
| Every photo is 96 px high; foreign tiles are about 272 px high and show all ingredients at 360 px, text x1.0 | the photo and height test and the real-font test (en, de, es, fr, ru, lo) |
| Nothing overflows with big text | the x2.0 and x3.0 tests |
| Orders and the transfer note stay Vietnamese | the order test; `static_transfer_note.dart` unchanged |
| TD2 to TD6 recorded, docs match the app | reviewer |
| All gates pass | `make check`, exit code 0 in the review report |
| Japanese, Chinese and Korean descriptions fit in 3 lines and draw correctly | owner on a real phone: the app doesn't bundle these fonts, so tests can't check them; unverified until then |
| The free lines above the price look right, also for a dish without a translation | owner; unverified until then |

No security review: display only.

## Release

The customer web build. It needs the backend with step 15 to show any translation; with an older backend every dish shows its Vietnamese name only, in the larger tile.
