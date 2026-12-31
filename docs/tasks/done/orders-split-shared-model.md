---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: [orders-split-backend-payment-time]
securityReview: required
---

# Shared: `Order.paymentFinishedAt`

## Sources

`lib/shared/models/order.dart`, `lib/shared/api/order_repository.dart` (copies via `copyWith`), existing model tests under `test/`.

## Goal

- `Order` gets `final DateTime? paymentFinishedAt`, parsed in `fromJson` like `paymentDueAt` (missing or `null` is null; a non-string is a `FormatException`; stored as UTC). Not in `toJson` (server-owned, a POST with it is 400).
- A getter `DateTime get sortTime => paymentFinishedAt ?? placedAt` (the one place the fallback lives).
- `copyWith` keeps the field. If a status update in `OrderRepository` builds a local copy, it must not invent a time.
- No new dependency, no other model change.

## Tests written with the change

fromJson with a value, with `null`, with the key missing (old server), with a bad type; `toJson` omits it; `sortTime` fallback; `copyWith` keeps it.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour above | `make test`, `make analyze`, `make format-check` (gates) |
| Backend JSON and model agree | `code-reviewer` (review) |
