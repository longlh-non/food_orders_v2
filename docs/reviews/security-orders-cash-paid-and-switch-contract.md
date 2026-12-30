---
task: orders-cash-paid-and-switch-contract
status: passed
p0: 0
p1: 0
---

# Security review: orders-cash-paid-and-switch-contract

## Gates

| Command | Exit | When |
|---|---|---|
| `make -j6 --output-sync=target check` (every gate, run in parallel; 1328 app tests, 1205 backend tests) | 0 | first candidate, after fix round 1, and on the final version |
| `git diff --stat` (only `CLAUDE.md` and `docs/decisions.md` changed) | 0 | first candidate |

## Findings

Round 1 (security-reviewer): P0 0, P1 0, P2 1.

- P2: the new switch had no "total above 0" rule, so staff could make an unpaid transfer order of 0 VNĐ, which `POST /orders` refuses. **Fixed:** 409 with the shared fixed text.

Checked and clean: staff gate before the lookup; session, password and lock rules; no request data or `customerKey` in replies or streams; the guarded write and races; the cap exemption (staff only); the status log; the accepted risks. The customer allow-list in both deployed Caddyfiles doesn't match the new path, so no Caddy change is needed.

## Re-review 1

P0 0, P1 0, P2 0. The finding above is closed and there is no regression. Two wording fixes were made afterwards (see the execute report); they were not reviewed again.

## Tests suggested for the backend card

- An unknown id without credentials is 401, not 404.
- A present but invalid session is 401, also during a lock.
- A second switch is 409.
- A total of 0 is 409, with the method unchanged and no log row.
- A failed log insert leaves the method unchanged.
- No stream event carries `customerKey`.
- The switch works with 30 or more unpaid static orders.

## Unverified (owner acceptance)

- On the real server, the customer host answers 404 for `/api/orders/<id>/staff-switch-to-static-transfer`.
