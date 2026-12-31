---
task: orders-split-contract
status: passed
p0: 0
p1: 0
---

# Review: orders-split-contract (docs only)

Changed: `CLAUDE.md`, `docs/decisions.md` (D1, D2, D12, D13). No code, config or other file.

## Gates

| Command | Exit |
|---|---|
| `git diff --stat -- CLAUDE.md docs/decisions.md` (only these two files changed by this task) | 0 |
| `make check` (final candidate, after the P2 wording fixes) | 0 |

## Findings

Round 1 (code-reviewer): P0 0, P1 1, P2 6.
- P1: the `renew-payment` row did not mention `paymentFinishedAt`. Fixed.
- P2: `my-orders/stream` row, `payment-qr` "held in" wording, "before payment methods" replies line, field rules restated instead of cross-referenced, "unpaid transfer" notification wording, unpaid static cap counters. All fixed.

Re-review 1 (code-reviewer): P0 0, P1 0, P2 2.
- P2: historical step-8 "Deploy order" bullet read as if cash still posts `preparing`. Fixed (reworded).
- P2: the card's "every row that returns an order" excludes `payment-qr`, which returns no order. Not a defect; no change needed.

## Decisions made during the work

- D12: a cash `POST` with `preparing` is 400, with no compatibility window (owner confirmed the strict default). A stale customer tab fails until reloaded.
- D13: customer and staff switch-to-cash end in `awaiting_payment` (owner answer).
- The executor recorded only D1, D2, D12, D13 in `docs/decisions.md`; D3 to D11 (layout defaults) belong to the layout card.
- Follow-up recorded in `orders-split-backend-payment-time`: a test that both unpaid-static-cap counters key on method and status.
- Unverified: nothing here is runtime behaviour; the backend, shared model and screen must still follow the contract (later cards).
