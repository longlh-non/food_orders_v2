---
task: text-bigger-bolder-theme
status: passed
p0: 0
p1: 0
---

# Review: text-bigger-bolder-theme (code-reviewer)

Owner answers: TXT1 to TXT6 take the defaults (2026-12-06). The owner widened the scope on 2026-12-06 after the first run (see the card).

## Changed paths

- `lib/shared/theme.dart`: a new `_textTheme()` (font size and weight of 9 styles, nothing else), used by both `customerTheme()` and `restaurantTheme()`. The doc comment holds the old → new table.
- `test/helpers/l10n_app.dart`: `l10nApp` now uses the app theme by default, so the 360 px and large-text tests run on the real theme.
- `test/theme_test.dart`:
  - sizes and weights of all 9 styles in both themes;
  - headline and display untouched;
  - the same text theme in both apps;
  - the values survive the per-language merge in `vi`, `lo` and `ja`;
  - the user's text scale is unclamped (x2.0 renders twice as tall).
- `test/customer_l10n_test.dart` and `test/restaurant_l10n_test.dart`: `ja` added.
- Page fixes (scope widened by the owner):
  - `lib/customer/pages/menu_page.dart`: the grid's `mainAxisExtent` is `250 + 16 * (textScale - 1)`, exactly 250 at normal size;
  - `lib/restaurant/pages/export_month_dialog.dart`: `isExpanded: true` on the month dropdown.
- Three test-side fixes: `test/cart_page_test.dart`, `test/order_status_actions_test.dart`, `test/static_order_card_test.dart`.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=` or shows its result.

| Command | Exit | Log |
|---|---|---|
| `make test` after step 1 alone (the `l10nApp` default theme, before any text change) | 0 (+1125) | `txt1-test-step1.log` |
| the text change, first run | 2 (11 overflow failures, stop rule) | `txt1-test.log`, `txt1-failures.log` |
| `make analyze`, `make test` (+1150), `make format-check`, `make boundaries`, `make check` after the page fixes | 0 | `txt2-*.log` |
| `make check` (final, local Flutter 3.50.1, after the comment fix) | 0 | `txt-final-check.log` |
| `bootstrap` + `make check` on CI's pinned Flutter 3.47.7, on a copy of the tree | 0 (+1150, backend +1166) | `txt-pin-check.log` |

## Findings: P0 0, P1 0, P2 3

- **P2-1:** the unclamped-scale test builds its own `MediaQuery` inside `l10nApp`, so it would not catch a clamp added in the real apps' `MaterialApp.builder`. The real guard is a grep of `lib/` for `TextScaler`, `textScaleFactor` and `MediaQuery(`: the only uses are `MediaQuery.textScalerOf` (read only). **Accepted.**
- **P2-2:** the comment on the grid tile was stale, with magic numbers. **Fixed:** the comment now explains 250 px and the 16 px per 1x.
- **P2-3:** the tile height is untested at runtime with Lao or Japanese menu text and a nonlinear OS text scaler. **Unverified;** owner check.

## Decisions made during the work

- **Tile height grows by 16 px per extra 1x of text scale.** The overflow was 8 px at x2.0, so 8 px at x2.0 doubled gives the margin. Alternatives: a larger `childAspectRatio` (depends on the width) or a fixed taller tile (wasteful at normal size).
- **The cart, order-card and static-card failures were fixed in the tests, because the widgets work.**
  - **Cart:** the lazy list no longer builds the name field after scrolling down to the radio, so the test now searches upward (offset -100).
  - **Order card:** the card is about 1600 px tall in the test font and the window is 1400 px, so the test calls `ensureVisible` before the tap. In the app the page scrolls.
  - **Static card:** the 36.0 in the assertion was the card's left edge (`confirm.dx < cash.dx`), not a tap-target minimum. The buttons now wrap onto two lines, so the assertion became a reading-order check: above, or on the same row and to the left. A swapped pair still fails. What it no longer says is "fit on one row", which the test never claimed.
  - The reviewer judged each of the three as strict as before.
- **The doc table sits on `_textTheme()` itself.** The card asked for a doc comment with the table but not where.
- **`ja` was added by editing the shared language loop** in the two l10n test files, so it covers every group that uses that loop.
- **Headline and display tests assert "no fontSize in the raw theme"**, not Material's 24 and 57. The card says they are unset, and that is true.

## Unverified

- How the bold looks with real fonts, in Vietnamese and in Lao, Chinese, Japanese, Korean and Russian (TXT6).
- Tall cards at x2.0 on a phone: over 1500 px in the test font. They scroll, but may feel heavy.
- The tile height with a nonlinear OS text scaler.
