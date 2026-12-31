---
task: orders-split-shared-model
status: passed
p0: 0
p1: 0
---

# Review: orders-split-shared-model

Changed: `lib/shared/models/order.dart`, `test/order_payment_test.dart`.

## Gates

| Command | Exit |
|---|---|
| `make analyze` | 0 |
| `make test` (1293 tests) | 0 |
| `make boundaries` | 0 |
| `make format-check` | 0 |
| `make -j6 --output-sync=target check` (every gate, run in parallel; 1293 app tests, 1205 backend tests) | 0 |

The full check ran on the frozen candidate while the reviews were out. No code changed afterwards (file hashes compared before archiving), so it is the final candidate.

## Findings

Round 1 (code-reviewer): P0 0, P1 0, P2 3. No fix round was needed.

- P2-1: the "never makes one up" half of the `copyWith` test is weak, because `copyWith` has no parameter for the time. Left as is: the card asks for the "keeps it" half, which is a real check.
- P2-2: `copyWith(status: awaiting_payment)` on a paid order would keep the old time, while the server clears it. Nothing in `lib/` calls `copyWith` on an order, and its doc comment says only the server changes the time. No change.
- P2-3: `sortTime` can be UTC (payment time) or local (`placedAt`). **Follow-up for `orders-split-restaurant-layout`:** sort and detect ties with `compareTo`, never `==`, which also compares the UTC flag.

Security review: `security-orders-split-shared-model.md`.

## Decisions made during the work

- **`securityReview: required` was added to the card** before the review, because the change touches JSON parsing (`CLAUDE.md`, "Safety policy").
- **One parser reads both server times** (`_readServerTime`, formerly `_readPaymentDueAt`). `paymentDueAt` behaves as before.
- **`copyWith` has no `paymentFinishedAt` parameter**, so app code can't set the time that way.
- **`OrderRepository` is unchanged:** it stores the server's replies and builds no local copies. A test checks that the time arrives through a staff call.

## Unverified

Nothing shows or sorts by this time yet; that comes with `orders-split-restaurant-layout`.
