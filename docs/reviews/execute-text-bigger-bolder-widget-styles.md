---
task: text-bigger-bolder-widget-styles
status: passed
p0: 0
p1: 0
---

# Review: text-bigger-bolder-widget-styles (code-reviewer)

Owner answers: TXT1 to TXT6 take the defaults (2026-12-06).

## Changed paths

- `lib/customer/pages/menu_page.dart` (`_CategoryTile`): the unselected label's weight is `null` instead of `FontWeight.w500`, so it takes the theme's `labelMedium` weight (w600). The selected label stays `FontWeight.bold`, and is still told apart by its colour, tinted background and no shadow.
- `test/menu_page_test.dart`: the "selected tile is highlighted" test now checks that the unselected weight equals `textTheme.labelMedium.fontWeight` and differs from the selected one; `pumpPage` takes an optional `locale` (default `vi`); a new test "the tab bar fits at 360 px (text x2.0) in vi / lo / ja".

The re-run search of `lib/` for `fontSize`, `FontWeight`, `TextStyle(` and `textTheme.` matches the card's tables A, B and C. No new hard-coded weight or size and no missed owner exception. `orders_page.dart:656` is colour-only.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test`, `make format-check`, `make boundaries`, `make check` | 0 | `wstyles-*.log` |
| `make check` (final, after a test comment; +1202, backend +1166) | 0 | `wstyles-final-check.log` |

## Findings: P0 0, P1 0, P2 3

- **P2-1 (fixed, comment):** the test font draws every glyph as a 1 em square with a line height of about 1.0, so the `lo` and `ja` runs change only the label text and width. They do not model the taller Lao or CJK line heights. The test now says so. Whether real Lao and Japanese glyphs fit the tab bar (96 px at x2.0, estimated margin about 88) is owner acceptance on a phone: **unverified**.
- **P2-2 (accepted):** the "label not cut" check is close to vacuous (one line, no ellipsis); it is the same check as the existing test. The real protection is the RenderFlex overflow exception and the rect checks.
- **P2-3 (accepted):** the highlight test relies on the tile being the first `Container` under `Tab` (true today), and nothing pins the unselected weight to w600; the card asks only for equality with the theme.

The reviewer reasoned from the code that the new test fails if the tab bar is too short (the tile would overflow its `Column`). The executor's `+20` experiment failed 53 tests but they did not look at which; the new test itself was not seen to fail on a too-small bar.

## Decisions made during the work

- **`fontWeight: null` instead of reading the weight from the theme:** the widget stays simple and the test pins the result to `labelMedium`.
- **A `locale` parameter on the shared `pumpPage` helper** instead of a separate pump for the new test.
- **"Each tile's height is within its `Tab`"** read as: the tile's top and bottom, and the label's bottom, lie inside the `Tab` rect (0.5 px tolerance).
- **`_CategoryBar` left unchanged:** the new test passed first time in all three locales.

## Unverified

- Whether w600 versus w700 looks different on the phone (the test font ignores weight).
- How real Lao, Japanese and Chinese glyphs fit the tab bar at large text sizes.
