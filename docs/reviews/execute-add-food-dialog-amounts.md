---
task: add-food-dialog-amounts
status: passed
p0: 0
p1: 0
---

# Review: choose how many of each topping and drink

The two `CLAUDE.md` sentences (requirement 6) were approved by the owner and added on 2027-01-01, after the gates below; only documentation changed.

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1506 app tests, 1240 backend tests) | round 1 candidate |
| `make -j6 --output-sync=target check` | 0 (1508 app tests, 1240 backend tests) | round 2 candidate |
| `make -j6 --output-sync=target check` | 0 (1509 app tests, 1240 backend tests) | with the fix for "Hủy" |
| `make -j6 --output-sync=target check` | 0 (1509 app tests, 1240 backend tests) | final candidate, with the wording "Chỉnh sửa món ăn" |

No security review: no endpoint, parsing, dependency or network change. The server already accepts, prices and limits repeated toppings.

## Round 1 (code-reviewer: P0 0, P1 1, P2 7)

- **P1-1, "no total when editing" wasn't really tested. Fixed:** the test lists every price in the edit dialog and expects only the toppings' own.
- **P2-2, real, older than this card, fixed.** Two very fast activations of "Thêm" closed the menu page as well. The new test failed before.
- **P2-3, P2-4, P2-5, P2-7:** tests and one wording in `docs/decisions.md` improved.

## Re-review 2 (P0 0, P1 0, P2 2 new)

- **P2-8, fixed after this review:** "Hủy" had the same fault as "Thêm". Same guard, own test, covered by the final gates only.
- **P2-9, accepted:** screen readers now read the visible text "Chỉnh sửa món ăn" instead of "Sửa Xôi thịt". The dish name is read with it.

## Deferred (P2)

- Keyboard users may lose their place when a minus or plus turns off (at 0 or at the limit).
- Repeats are grouped by name, so two different toppings with the same name would show as "x2".

## Decisions made during the work

- **Order of work:** run before `menu-tile-white-space` and before PRs #11 and #12 are merged, because the owner asked for it now.
- **The price line** (dish name and price with toppings) was removed during the previous card's review, at the owner's request, and reviewed here.
- **Found by a test:** two very fast presses on plus counted as one. Now both count, and the limit still holds.
- **A test was reversed on purpose:** "a topping picked twice counts once on the line" is now "is two of it".
- **Added by the owner during the work:** the pencil became the text "Chỉnh sửa món ăn". It is written with accents, like the rest of the app.

## Unverified (owner)

- On a real phone: choosing amounts, and what a real screen reader says.
- The Vietnamese drafts "Tăng số lượng", "Giảm số lượng", "Tối đa 10 topping cho mỗi món" and "mỗi phần", and the other 9 languages.
