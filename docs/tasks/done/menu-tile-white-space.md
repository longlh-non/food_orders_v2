---
executor: task-executor
scopes: [customer]
workKinds: [flutter]
blockedBy: [unpaid-order-blocks-new-order]
---

# Menu tile: remove the empty space

## Source

Owner request, 2026-12-31: "Remove the unused white space in the food tile". Read as the tiles on the menu page, all tabs (TW1).

**Overlap:** `menu_page.dart` is also edited by `add-food-dialog-amounts`, `menu-names-customer-display` and `icons-shared-list`. Run them one at a time. Best before `menu-names-customer-display`, which adds a line to this tile.

## Where the space comes from

Every tile is 250 px high at the normal text size, set by one formula for the whole grid. The content is shorter, and a `Spacer` between the name and the price takes up the rest. Calculated from the code, not measured:

| Text size | Name | Tile now | Empty now | Tile after |
|---|---|---|---|---|
| x1.0 | 1 line | 250 | about 61 | about 216 |
| x1.0 | 2 lines | 250 | about 38 | about 216 |
| x2.0 | 1 line | 266 | about 54 | about 262 |
| x2.0 | 2 lines | 266 | about 8 | about 262 |

## Design

1. **Compute the tile height from what is in it:** card margin, picture (96), text padding, two lines of the name at the user's text size, a small gap, and the 48 px price row. Two name lines are always counted, because all tiles in the grid share one height.
2. **The picture takes what is left over.** With a one-line name it becomes about 23 px taller, so no empty line remains; with a two-line name it stays 96. The `Spacer` goes away.

Rejected: always leaving room for the second line (some white space stays), cutting names to one line (hides which dish it is), and a separate height per row (much more code for a small gain).

## Owner decisions

| Id | Question | Default |
|---|---|---|
| TW1 | Is "food tile" the tile on the menu page, not a row in the dish dialog? | The menu tile |
| TW2 | Pictures side by side may differ in height by one text line (about 23 px). OK? | Yes. If not, all pictures stay 96 px and one-line names keep about 27 px of empty space |

## Requirements

- Take the line height from the resolved `titleSmall` style and the phone's text scaler, not from a fixed number, and round up. Update the comment above the formula with measured numbers.
- The price row stays at the bottom, so prices line up across a row.
- All tiles in a grid keep the same height, with or without a picture and sold out or not.
- The sold-out label stays on the picture. It is centred in the top 96 px today, which still falls on a taller picture.
- The placeholder fills the same area as a photo. The "+" keeps its 48 px tap area.
- No change to text sizes, the number of columns, or the space between tiles.

## Tests

- x1.0 at 360 px: the tile is lower than 250 px, and the gap between the bottom of the name and the top of the price row is at most 8 px, for a one-line and for a two-line name.
- No overflow at 360 px with text x1.0, x1.3 and x2.0, with a one-line, a two-line and a cut-off name, a long price, and a sold-out item; also at 1000 px.
- The picture is at least 96 px high in every case; all tiles are equally high; the sold-out label lies within the picture.
- Existing grid, picture and cart-button tests still pass. One that expects the old height is updated and named in the review.

Tests may draw with a wider substitute font, so they prove the layout, not where a name wraps on a phone.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| No empty band between the name and the price | the gap test |
| Nothing overflows at 360 px with text x2.0 | the overflow tests |
| Sold-out and picture-less tiles still look right | the picture and label tests |
| TW1 and TW2 recorded in `docs/decisions.md` | reviewer |
| All gates pass | `make check`, exit code 0 in the review report |
| It looks right on a real phone, with real photos | owner; unverified until then |

## Release

Customer web build only.
