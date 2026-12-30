---
task: orders-split-backend-payment-time
status: passed
p0: 0
p1: 0
---

# Security review: orders-split-backend-payment-time

## Gates

| Command | Exit |
|---|---|
| `make backend-analyze`, `make backend-test`, `make boundaries`, `make format-check` (reviewed candidate) | 0 each |
| `make check` (final candidate, same code) | 0 |

## Findings

Round 1 (security-reviewer): P0 0, P1 0, P2 0.

The reviewer read the `backend/lib` diff, the card and the relevant parts of `orders_api.dart`. They did not read the test changes; the code-reviewer did.

Checked clean:
- SQL: only compile-time constants are interpolated, every value is a placeholder, and the argument order matches.
- A client can't set the field: 400 on `POST`, ignored by `PATCH`; the value is always the server clock.
- The staff gate and the customer-key check run in the same order as before.
- No key or hash in replies, streams or the status log. The CSV and reports build their own columns.
- The unpaid static cap and the expiry sweep never match a cash order.
- Step 14 is one nullable `ADD COLUMN` in a transaction, with no data-loss path.

Notes, not findings: a switched order now waits for staff instead of going straight to the kitchen, which narrows the earlier accepted risk. Unpaid cash orders inflate the restaurant badge during a flood (already in "Known limitations").

## Needs real-environment confirmation

- Step 14 on the owner's real database, after a dated backup.
