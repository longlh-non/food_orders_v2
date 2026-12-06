---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: []
---

# Bigger, bolder text for both apps, in the shared theme

## Why

Owner request (2026-12-05): "UI update: make application's text more bold and bigger". Both apps already share `lib/shared/theme.dart`, so the change goes there once, as one `TextTheme`. No widget is edited by this card. The few widgets that set their own weight are handled by `text-bigger-bolder-widget-styles`, which runs later.

This card assumes the recommended answers to TXT1-TXT4 and TXT6 (see "Open decisions"). **Do not start it until the owner has answered them, or has said "use the defaults".** Write the answers in a "Decided by the owner" section at the end of this card before you implement.

## Sources

- `lib/shared/theme.dart`: `customerTheme()` and `restaurantTheme()`, both `ThemeData(colorScheme: _brandScheme(), useMaterial3: true, ...)`. Today neither sets `textTheme`, so all text uses Material 3's default sizes.
- `test/theme_test.dart`: one loop over both themes, plus shared-scheme and card checks.
- Who uses the themes: `lib/customer/main.dart:42`, `lib/restaurant/main.dart:47`, `lib/dev/demo.dart:57, 87, 94`. None of them needs to change.
- `test/helpers/l10n_app.dart`: `l10nApp(...)` builds a `MaterialApp` **with no `theme`**. Every 360 px overflow test except the language picker uses it. So today those tests run on Flutter's **default** theme, not the app's, and **a theme-only change would not reach any of them**. This card fixes that first (requirement 1).
- Earlier theme cards with the same shape: `docs/tasks/done/theme-primary-color-7e1109.md`, `docs/tasks/done/theme-secondary-color-eee9e3.md`.

## Background in plain words

- **Text styles.** Material names its text styles by role: `body*` (normal text), `title*` (card titles, the cart total, menu item names and prices), `label*` (buttons, chips, small labels), and `headline*` / `display*` (big headings). Most widgets in this app pick a role, or none, which means `bodyMedium`. So changing the roles in one place changes nearly all the text in both apps.
- **Why explicit numbers, not "x 1.15".** The theme's own `textTheme` holds no font sizes. Flutter adds the sizes later, per language (`Theme.of` merges a per-script "geometry", with different line heights for scripts such as Lao or Japanese). So `TextTheme.apply(fontSizeFactor: ...)` on the raw theme fails an assert (it has no size to multiply). Explicit `fontSize` and `fontWeight` per style win over that geometry, while each script keeps its own line height. That is the planner's reading of the Flutter source; the locale test below confirms it.
- **The user's text size still applies.** The sizes here are the *starting* sizes. The phone's own text-size setting (`TextScaler`) is multiplied on top, as today. Nothing in this card may clamp or replace it.

## Font check

- **No font is bundled.** `pubspec.yaml` has no `fonts:` section and `theme.dart` sets no `fontFamily`. On the web, Flutter downloads **Roboto** at run time for Latin, Vietnamese and Cyrillic text, and **Noto** fallback fonts on demand for other scripts (Lao, Chinese, Japanese, Korean). Both come from Google's font servers, the CDN mentioned under "Weak points" in `CLAUDE.md`.
- **Weights may not render as asked.** The planner's understanding, **unverified**: the web build may load only some weights of these fonts. A missing weight is then either faked by thickening the strokes or snapped to the nearest real weight. So `w500` (medium) may look the same as regular on screen, and Lao or CJK text may look bolder or lighter than the Latin text next to it. That is one reason TXT2 recommends `w600` for titles and labels: it is more likely to show a visible change.
- **Widget tests can't see this.** `flutter test` draws every glyph as a square box of the font size. So the tests check sizes and overflow, and they are on the safe side for width (squares are wider than real letters). They are blind to weight: real bold letters are a few percent wider than regular, which the tests don't model. How it looks, in all 10 languages, is owner acceptance in a browser (TXT6).
- If the owner finds the bold weak or uneven, the fix is to bundle a font with real weights. That is a new asset and a separate decision (TXT7), not part of this card.

## Goal

1. **Tests use the app's theme.** Add an optional `ThemeData? theme` parameter to `l10nApp` in `test/helpers/l10n_app.dart`, defaulting to `customerTheme()`. Write a short comment that says why one default is enough for restaurant pages too: both themes share the colour scheme and (after this card) the text theme, and the only difference, the customer `cardTheme`, changes the card's corner radius, shadow and clip, not its size or padding. No test file needs to pass a theme.
   - Run `make test` **after this step alone** and before step 2. If anything fails, that is fallout from the brand colour scheme, not from the text. Fix it in the test, or report it if a fix would need a widget change.
2. **One text theme.** In `lib/shared/theme.dart` add one private function, e.g. `TextTheme _textTheme()`, and pass `textTheme: _textTheme()` in **both** `customerTheme()` and `restaurantTheme()`. It sets **only** `fontSize` and `fontWeight` of the styles listed below, nothing else: no colour, height, letter spacing or font family. Add a doc comment with the table (old value, then new value) so the owner can read it in one place.
3. **The default values (TXT1, TXT2):**

   | Style | Used for (examples in this app) | Size now -> new | Weight now -> new |
   |---|---|---|---|
   | `bodyLarge` | text fields, input text | 16 -> 18 | w400 -> w500 |
   | `bodyMedium` | all plain text: item lines, banner, notes, error lines, snackbars, the transfer note | 14 -> 16 | w400 -> w500 |
   | `bodySmall` | toppings line on the restaurant card, field helper text | 12 -> 14 | w400 -> w500 |
   | `titleLarge` | app bar titles, the cart total | 22 -> 24 | w400 -> w600 |
   | `titleMedium` | order card title, payment page messages | 16 -> 18 | w500 -> w600 |
   | `titleSmall` | menu item name and price, restaurant order total, dialog section titles | 14 -> 16 | w500 -> w600 |
   | `labelLarge` | every button, chips, the "Hết hàng" pill | 14 -> 16 | w500 -> w600 |
   | `labelMedium` | category tab labels, payment page field labels | 12 -> 14 | w500 -> w600 |
   | `labelSmall` | badge count and other tiny labels | 11 -> 12 | w500 -> w600 |

   `display*` and `headline*` are **not** set (they are already large: dialog titles and the old payment page's amount, `headlineSmall` 24). The "now" column is Material 3's 2021 default; confirm it from the Flutter SDK in use and write the real values in the doc comment if one differs.
4. **No other change.** No widget file, no `MediaQuery` or `TextScaler` override anywhere, no `fontFamily`, no `pubspec.yaml` change, no new dependency, no `CLAUDE.md` edit.
5. **Stop rule for overflow.** If an existing overflow test fails after step 2, **do not edit the widget.** Several widget files are being changed by the queued public-site cards (`menu_page.dart`, `cart_page.dart`, `payment_qr_page.dart`, `orders_page.dart`, see "Queue position"). Stop and report which test fails, at which width, scale and language, and by how many pixels. The owner then picks a smaller step (TXT1), or the fix is added to `text-bigger-bolder-widget-styles`.

## Non-goals

- Editing any widget's own style (that is `text-bigger-bolder-widget-styles`).
- A different text size per app (TXT3 default is both; see there if the owner says one).
- Bundling a font, `google_fonts`, or any new dependency.
- Changing icon sizes, paddings, button heights or card layouts.
- `web/index.html`, `web/manifest.json`.

## Tests written with the change

In `test/theme_test.dart` (inside the existing loop over both themes, unless noted):

- **Sizes and weights:** for each of the 9 styles in the table, `theme().textTheme.<style>!.fontSize` and `.fontWeight` equal the new values. Keep the expected values in one table in the test, not 18 separate literals scattered around.
- **Untouched styles:** `headlineSmall` and `displayLarge` have no `fontSize` set in the raw theme (null), so they still come from Material.
- **Same text in both apps (outside the loop):** `customerTheme().textTheme == restaurantTheme().textTheme`.
- **Survives the per-language merge:** a widget test that pumps `l10nApp(locale: ..., home: Builder(...))` for `vi`, `lo` (a "tall" script) and `ja` (a "dense" script), reads `Theme.of(context).textTheme.bodyMedium` and `labelLarge`, and checks they have the new size and weight in every one. This proves Flutter's per-script geometry does not undo the change.
- **The user's text size is not clamped:** pump a `Text('Ab')` styled `bodyMedium` under `l10nApp` at `TextScaler.linear(1.0)` and again at `2.0`; the rendered height at 2.0 is twice the height at 1.0 (within 0.5 px). That fails if anyone later adds a clamp.
- Keep every existing assertion (colours, contrast, cards, Material 3).

Layout tests (no new widget code):

- Every existing 360 px / large-text test now runs on the app's theme through the `l10nApp` default (requirement 1). They must all pass unchanged. The ones the planner found:
  - customer: `add_food_dialog_test.dart` ("every step fits at 360 px"), `cart_page_test.dart` ("failure text fits", "$label fits at 360 px (text x2.0)", the 360 x 500 form test), `menu_page_test.dart` (tab bar, last tile, 2 columns, 60-character name, long price, mixed grid, last tile clear of the cart button), `menu_sold_out_test.dart`, `payment_qr_page_test.dart`, `static_qr_payment_page_test.dart`, `customer_l10n_test.dart` (de, ru, lo at x1.0 and x1.5);
  - restaurant: `orders_page_test.dart` ("long name, 4 toppings and a big price", "payment lines fit", "both buttons fit at 360 px", the main button "Đánh dấu đã phục vụ" next to the total), `order_status_actions_test.dart` (cards, picker and dialogs at 360 px, x2.0), `static_order_card_test.dart`, `menu_edit_page_test.dart`, `menu_add_form_test.dart`, `export_month_test.dart`, `staff_login_test.dart`, `restaurant_l10n_test.dart`;
  - shared: `shared/language_picker_test.dart` (already uses both real themes).
- **One added language:** add `ja` to the locale lists of the 360 px groups in `test/customer_l10n_test.dart` and `test/restaurant_l10n_test.dart` (today `de`, `ru`, `lo`), so a "dense" script runs through the same screens. Same scales as today. Neither file is named by a queued card.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Both themes carry the 9 sizes and weights from the table; headline and display styles untouched; both apps' text themes are equal | `test/theme_test.dart` via `make test` (gate) |
| The sizes and weights survive the per-language merge in `vi`, `lo`, `ja` | the locale widget test (gate) |
| The user's text scale still applies, unclamped (x2.0 renders twice as tall) | the scale widget test (gate); reviewer greps `lib/` for `TextScaler`, `textScaleFactor`, `MediaQuery(` and finds no new clamp |
| `l10nApp` uses the app theme by default; every existing 360 px / x2.0 test passes on it, plus `ja` in the two l10n test files | `make test` (gate) |
| `make check` green | `make check` exit 0 (gate) |
| Only `lib/shared/theme.dart`, `test/theme_test.dart`, `test/helpers/l10n_app.dart`, `test/customer_l10n_test.dart`, `test/restaurant_l10n_test.dart` changed; no widget file, no `pubspec.yaml`, no new dependency; the doc comment holds the old -> new table | `code-reviewer` (review) |
| Text is clearly bigger and bolder in both apps and still fits on the owner's phone and the restaurant tablet; bold looks consistent in Vietnamese and in Lao, Chinese, Japanese, Korean and Russian | owner acceptance in a browser and on the devices named in TXT6: **unverified** until done |

## Environment limits

Agents can't see rendered fonts or weights, can't open a phone, and the test font ignores weight. Whether `w500` / `w600` show as real medium or semibold on the web, and whether the Noto fallback fonts for Lao and CJK load in those weights, is unverified until the owner looks.

## Queue position

- This card touches no file named by a queued card (`order-privacy-shared-client`, `order-privacy-customer-state`, `order-privacy-customer-pages`, `order-privacy-restaurant-feed`, `public-site-l10n-strings`, `public-site-customer-cart-errors`). So it has no `blockedBy`.
- **Recommended: run it now, before the next Flutter UI card in that queue starts** (ideally before `order-privacy-customer-pages` and `public-site-customer-cart-errors`). Then those cards build their new banner, cart errors and pages, and their own 360 px tests, against the final text size, instead of being broken by it afterwards.
- Side effect to tell the executor of the queued cards: after this card, `l10nApp` renders with the app theme, so any new widget test they write gets the bigger text and the brand colours automatically.
- `material-ui-migration` (blocked on the owner) will later change the `material.dart` import line in `theme.dart` and `l10n_app.dart`; a one-line rebase.

## Open decisions (owner) — defaults assumed above

- **TXT1: how much bigger?** Default: **+2 px** on every body, title and label style (body 14 -> 16, about 14 % bigger), labelSmall +1. Headings unchanged. Alternatives: +1 px (subtle), or +3/+4 px (much bigger; more wrapping on a 360 px phone, more chance the stop rule triggers).
- **TXT2: how bold?** Default: **body w500 (medium); titles, buttons, chips and labels w600 (semibold).** Alternatives: everything w500 (gentler, but may look unchanged on the web, see "Font check"); or body stays w400 and only titles, buttons and labels get bolder.
- **TXT3: which app?** Default: **both** (one shared theme, as for the colours). If only one: the text theme is passed only in that app's theme function, and the "both equal" test is dropped.
- **TXT4: exceptions?** Default: **none.** Prices (menu tile, cart total, order card) and the transfer note grow with their styles like everything else. Only headline and display styles (dialog titles, the old payment page's amount) stay as they are. Say if prices or the transfer note should stay at today's size.
- **TXT6: where will you judge it?** Default: the owner's iPhone (customer site) and the restaurant tablet (restaurant site), each at the phone's normal text size and once at a large text size, in Vietnamese plus one look at Lao, Chinese and Russian.
- **TXT7 (later, only if needed):** if the bold looks weak or uneven in the browser, bundle a font with real weights (a new asset, an owner decision, its own card).

## Owner answers (2026-12-06)

The owner answered "text size (TXT) all defaults". So every decision takes the default written in this card:
- **TXT1:** +2 px on the body, title and label styles; headings unchanged.
- **TXT2:** body w500; titles, buttons, chips and labels w600.
- **TXT3:** both apps.
- **TXT4:** no exceptions; prices and the transfer note grow too.
- **TXT5:** the unselected category tab follows the theme (card 2).
- **TXT6:** the owner judges it on their iPhone (customer site) and the restaurant tablet, at normal and large text size, in Vietnamese with a look at Lao, Chinese and Russian.
- **TXT7:** bundling a font is only for later, if the bold looks weak.

## Scope widened by the owner (2026-12-06)

The first run stopped on the overflow stop rule: with the +2 px theme, 11 existing tests fail at text x2.0 on a 360 px phone (the menu tile overflows by 8 px at the bottom, the export dialog by 17 px on the right, and four more: the cart "Chuyển khoản selected" test, the order-card actions test, the static order card size check). The owner chose to **keep +2 px and fix the pages in this task**. So, for this task only, the executor may also edit the page and widget files that those 11 tests exercise, but:
- only to make the text fit (layout and sizing, such as flexible heights, wrapping, padding that scales with text), never to shrink the text or clamp the text scale;
- no behaviour change, no new strings, no changes to anything else in those files;
- every existing test stays as strict as before (same widths, same scales, same assertions). A test may change only if its assertion is itself wrong for the bigger text, and the report must say why for each;
- `text-bigger-bolder-widget-styles` still handles the category tab label and the other hard-coded styles; avoid editing that code here.
