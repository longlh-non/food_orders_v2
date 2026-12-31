---
task: orders-cash-paid-and-switch-contract
status: passed
p0: 0
p1: 0
---

# Review: orders-cash-paid-and-switch-contract (docs only)

Changed: `CLAUDE.md` and `docs/decisions.md` (D14 to D17, and one agent decision). No code or config.

## Gates

| Command | Exit | When |
|---|---|---|
| `make -j6 --output-sync=target check` (every gate, run in parallel; 1328 app tests, 1205 backend tests) | 0 | first candidate, after fix round 1, and on the final version |
| `git diff --stat` (only `CLAUDE.md` and `docs/decisions.md` changed) | 0 | first candidate |

## Findings

Round 1 (code-reviewer): P0 0, P1 2, P2 4.

- P1-1: the cancel wording in "Notifications" differs from D17. **Fixed:** it describes what the screen does today, so it stays, now marked as replaced by D17 and not built yet.
- P1-2: the new route's row didn't mention the live streams or the status log row. **Fixed.**
- P2-1: D14 didn't say which rule it replaces. **Fixed.**
- P2-2: "All five routes that change an order" was too broad. **Fixed** ("payment routes").
- P2-3: the status log sentence could be read as "a switch of an expired order isn't logged". **Fixed.**
- P2-4: the gate output had no exit code line. **Fixed** for the later runs.

## Re-review 1

Code-reviewer: P0 0, P1 0, P2 2. All six findings above are resolved.

- P2-A: the reason for the 0-total rule pointed to `POST /orders` without saying that it answers 400, not 409. **Fixed after the re-review.**
- P2-B: the 0-total rule was missing from the "Staff switch to transfer" bullet and from the decision log. **Fixed after the re-review.**

These two wording fixes are the only changes since the re-reviewed version; they were not reviewed again.

## Decisions made during the work

- **A cash order with a total of 0 can't be switched to transfer (409).** The card didn't cover it; the security review found the gap. Recorded in `docs/decisions.md` as an agent decision that the owner can overrule.
- **The cancel text on today's screen stays described** until `restaurant-confirm-payment-popup` replaces it.
- **"Five session-accepting routes" became six** everywhere, because the new route accepts a staff session.

## Follow-ups

- `orders-cash-paid-and-switch-backend` must also implement and test the 0-total rule: 409, method unchanged, no log row. That card was written before the rule. More test ideas are in the security report.

## Unverified

Until the backend card is done, `CLAUDE.md` describes behaviour that the server doesn't have yet: today it still refuses `paid` for cash, and the new route doesn't exist.
