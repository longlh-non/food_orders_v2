---
task: orders-split-contract
status: passed
p0: 0
p1: 0
---

# Security review: orders-split-contract (docs only)

## Gates

| Command | Exit |
|---|---|
| `make check` (final candidate) | 0 |

## Findings

Round 1: P0 0, P1 0, P2 4. All fixed in `CLAUDE.md`:
- "cheap global ordering outage" bullet (fake cash orders sit in the awaiting-payment column, no cap or expiry, also inflate the badge).
- unpaid static cap counters count only `bank_transfer_static` in `awaiting_payment`; a switch to cash frees the place.
- thin rollback note, now pointing to the all-four-together rule and the stale-build 400.
- accepted-risk clause: after a real transfer plus switch-to-cash, `confirm-payment` is 409 and staff reconcile by hand.

Re-review 1: P0 0, P1 0, P2 3 (rollback wording, "first move sets" vs cancel of an unpaid order, badge inflation by a cash flood). All applied before the final `make check`.

Checked clean: a client cannot set `paymentFinishedAt`; it leaks nothing; step 14 is a nullable `ADD COLUMN`; the customer-key boundary and rate limits are unchanged.

## Needs real-environment confirmation

The implementation (step 14, guarded writes, cash `POST` refusing `preparing`) belongs to the later cards. Behaviour of an old binary against a `user_version` 14 database is unverified.
