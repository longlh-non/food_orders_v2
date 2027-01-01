---
task: menu-descriptions-display
status: passed
p0: 0
p1: 0
---

# Review: Vietnamese name first, translation below

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1557 app tests, 1250 backend tests) | round 1 candidate (250 px tiles) |
| `make -j6 --output-sync=target check` | 2, twice: one test of the free line measured wrongly at text x3.0 | after the owner's change |
| `make -j6 --output-sync=target check` | 0 (1557 app tests, 1250 backend tests) | final candidate |

With the app's real fonts, all 25 dishes and drinks show in full at 360 px and text x1.0 in en, de, es, fr, ru and lo (a kept test). Japanese, Chinese and Korean passed the same test once with this computer's fonts.

## Round 1 (code-reviewer: P0 0, P1 2, P2 6)

- **P1-1, a change in the shared models. Not from this card:** a review fix of `menu-names-backend-translations`.
- **P1-2, no test of the photo's height. Fixed** with the owner's change: the test expects 96 px in every tile.
- **P2, fixed:** a comment that claimed too much.

## Re-review 2, after the owner's change (P0 0, P1 0, P2 4)

- **Fixed:** old rows in the card, a test name.
- **Changed after the review, in a test only:** the allowed free space at text x3.0, where the price shrinks and needs less than its line.

## Deferred (P2)

- That test takes the line height from the text style instead of measuring it.

## Decisions made during the work

- **TD3 to TD6 are the recommended answers.** The owner asked to run the cards at once.
- **TD2 was A, then the owner saw it and chose photos of one size** and higher tiles.
- **The equal photo size holds in Vietnamese too,** so a one-line name has one free line above the price again.

## Unverified (owner)

- How it looks on a real phone: the free lines, the small text, and Lao, Japanese, Chinese and Korean letters.
