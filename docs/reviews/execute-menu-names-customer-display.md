---
task: menu-names-customer-display
status: passed
p0: 0
p1: 0
---

# Review: menu names in the chosen language

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1549 app tests, 1249 backend tests) | round 1 candidate |
| `make -j6 --output-sync=target check` | 0 (1550 app tests, 1250 backend tests) | final candidate |

No security review: display only.

## Round 1 (code-reviewer: P0 0, P1 1, P2 9)

- **P1-1, no tile test for an identical translation. Fixed.**
- **P2, fixed:** a test for the picture label, a check that every language's tile text has a set line height, a clearer test name, dead test code removed.

## Re-review 2

P1-1 confirmed fixed: P0 0, P1 0, P2 2. Both are about tests that claim a little more than they measure (the picture's size; the line height with a fallback font).

## Deferred (P2)

- The two test points above. Whether a Lao, Chinese, Japanese or Korean name makes a tile's text higher than planned needs a look on a real phone.
- No test of the small line's contrast on a sold-out tile; the whole tile is dimmed, as before.
- "Xôi thịt (Thêm chả x2 (mỗi phần))" has double brackets when there are several of a dish.

## Decisions made during the work

- **The tile is one small line higher in every language but Vietnamese,** also when no item has a translation, so the grid doesn't jump.
- **In the cart the Vietnamese line comes after the toppings,** because it covers both.
- **"Mỗi phần" (per dish) is in Vietnamese in that line,** because staff read it.

## Unverified (owner)

- Both names readable on a real phone, also on a sold-out dish; Lao, Russian, Chinese, Japanese and Korean letters drawn correctly.
- How a screen reader reads the two names one after the other.
