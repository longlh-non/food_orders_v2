---
task: orders-cash-paid-and-switch-backend
status: passed
p0: 0
p1: 0
---

# Security review: orders-cash-paid-and-switch-backend

## Gates

| Command | Exit | When |
|---|---|---|
| `make -j6 --output-sync=target check` (every gate, run in parallel) | 2 | before the reviews: one old test still used cash to `paid` as its example of a 409; adapted |
| the same (1331 app tests, 1240 backend tests) | 0 | reviewed candidate, and again on the final version |

## Findings

Round 1 (security-reviewer): P0 0, P1 0, P2 0.

Checked and clean: the staff gate runs before the lookup; the session, password and lock rules are the shared ones; every SQL value is a placeholder; the write is guarded and in one transaction with its log row; replies, streams, logs and client errors carry no key, password or request data; only staff can pass the unpaid static cap, and switched orders count in its total; malformed stored data changes nothing; both deployed Caddyfiles leave the route off the customer host's allow-list.

Three notes that are not security findings are handled in the execute report (two comments, and orders stored without a payment method). A fourth: `sample/*.ods` isn't ignored by git, so it could be committed by accident.

## Unverified (owner acceptance)

- On the real server, `POST /api/orders/<id>/staff-switch-to-static-transfer` answers 404 on the customer host, and 401 on the restaurant host without staff headers.
