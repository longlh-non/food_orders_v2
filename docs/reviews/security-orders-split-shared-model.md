---
task: orders-split-shared-model
status: passed
p0: 0
p1: 0
---

# Security review: orders-split-shared-model

## Gates

| Command | Exit |
|---|---|
| `make analyze`, `make test`, `make boundaries`, `make format-check` | 0 each |
| `make -j6 --output-sync=target check` (final candidate) | 0 |

## Findings

Round 1 (security-reviewer): P0 0, P1 0, P2 0.

Checked clean:
- A malformed `paymentFinishedAt` costs one order: list replies skip that order, the live stream skips that event, and a single-order reply becomes the usual "invalid order" error.
- Error texts name the field only, never the value.
- The app never sends the field: `toJson` leaves it out.

Not read by the reviewer: `my_orders.dart`, `order_repository.dart` and the restaurant pages in full.

## Needs real-environment confirmation

A live stream with a malformed field in a real browser: unverified.
