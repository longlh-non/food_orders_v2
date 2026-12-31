---
task: restaurant-orders-sort-by-status
status: passed
p0: 0
p1: 0
---

# Review: restaurant orders sorted by status, then earliest payment first

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1389 app tests, 1240 backend tests) | reviewed candidate |
| `make -j6 --output-sync=target check` | 0 (1389 app tests, 1240 backend tests) | final candidate, after renaming one test and archiving |

No security review: the card doesn't ask for one and the diff only changes a sort on the screen.

## What changed

`splitOrders` sorts the left list by status (preparing, paid, finished, cancelled), then by payment time ascending, then by id ascending. The waiting list is unchanged.

## Findings (code-reviewer, round 1: P0 0, P1 0, P2 3)

- **P2-1, fixed.** One test kept its old name; renamed.
- **P2-2, no change.** The card says ids are timestamps, but the client chooses them, so that isn't guaranteed. The id only breaks exact ties and is unique, so the order is still stable.
- **P2-3, no change.** The row in `docs/decisions.md` states all three owner answers in its own words.

No P0 or P1, so there was no second round.

## Decisions made during the work

None beyond the card and the owner's answers in it.

## Unverified (owner)

- Whether the new order suits the kitchen on the real tablet and phone.
