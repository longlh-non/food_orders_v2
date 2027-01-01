---
task: menu-tile-white-space
status: passed
p0: 0
p1: 0
---

# Review: menu tile without the empty space

Measured with the real font at 390 px: 216 px at text x1.0 (was 250), 262 px at x2.0 (was 266).

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1515 app tests, 1240 backend tests) | round 1 candidate |
| `make -j6 --output-sync=target check` | 0 (1520 app tests, 1240 backend tests) | final candidate |

No security review: layout only. No existing test expected the old height.

## Round 1 (code-reviewer: P0 0, P1 1, P2 7)

- **P1-1, a long sold-out label was cut off at large text. Fixed:** it shrinks to fit. New tests cover all 10 languages at 360 px with text x1.0, x1.3 and x2.0; they failed before, first in German.
- **P2-3, P2-4, tests added:** the text size changing on a shown page, and 1000 px at x1.3.
- **P2-1, accepted:** the label is centred in the top 96 px, as the card describes, so it sits a little high on a taller picture.

## Re-review 2 (P0 0, P1 0, P2 2 new)

P1-1 confirmed fixed. Both new points are accepted: a long label doesn't grow with the text size past the tile's width, and part of its test holds by construction.

## Deferred (P2)

- Before `menu-names-customer-display`: measure the name's line height in Lao, Japanese, Chinese and Korean.
- No test shows a real photo, only the block drawn instead. Both fill the same space.
- At very large text the price shrinks to stay on one line. Older than this card.

## Decisions made during the work

- **Small gap of 4 px** between the name and the price row; the card asked for 8 at most.

## Unverified (owner)

- A real phone with real photos, and how readable a shrunk sold-out label is.
