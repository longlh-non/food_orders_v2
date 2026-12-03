---
task: status-finished-shared-cleanup
status: passed
p0: 0
p1: 0
---

# Review: status-finished-shared-cleanup

`securityReview: required` was added to the card by the executor before review. The change narrows what the order JSON parser accepts, which is a CLAUDE.md Safety-policy trigger.

## Change

### `ready` and `delivered` removed from the app
- **`lib/shared/models/order.dart`:**
  - `OrderStatus` is now `awaiting_payment, preparing, finished, cancelled`.
  - The doc comment says a stale `ready` or `delivered` is skipped like any unknown status.
  - The Vietnamese label cases are removed.
- **`lib/shared/localized_labels.dart`:** the two cases are removed.
- **Legacy handling deleted in:**
  - `lib/shared/api/order_repository.dart` (`activeOrders`)
  - `lib/customer/pages/menu_page.dart` (banner filter and its comment)
  - `lib/customer/pages/payment_qr_page.dart` (`switch`)
  - `lib/restaurant/pages/order_status_dialogs.dart` (doc comment)

### Strings
- **All 10 ARBs:** `statusReady`, `statusDelivered`, `orderMarkReady` and `orderMarkDelivered` were removed (plus their `@` metadata in vi). The files were regenerated (`flutter gen-l10n` exit 0).
- **Key check against HEAD:** each of the 10 files lost exactly these 4 keys and nothing else. The only additions are the 10 keys from `qr-static-l10n-strings`, earlier in this run.
- **`lib/shared/l10n/README.md`:** a section on the removal was added.

### Grep
The card's grep finds only the skip tests (`order_status_finished_test.dart`, `order_parsing_test.dart`). An extended grep also finds one prose comment, `orders_page.dart` "There is no \"ready\" step."

### Tests
- The fixtures in these files moved from `ready`/`delivered` to `finished`: `menu_client_test`, `order_calls_test`, `order_repository_refresh_test`, `order_status_finished_test`, `order_payment_test`, `orders_page_test`, `order_status_actions_test`, `menu_page_test`, `restaurant_l10n_test`.
- **Skip tests:**
  - `order_status_finished_test`: `ready` and `delivered` no longer parse.
  - `order_parsing_test`, new group: `fetchOrders` and `streamUpdates` skip such orders, keep the rest, and keep the stream going.

## Gates

| Command | Exit | Note |
|---|---|---|
| `flutter gen-l10n` | 0 | |
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Exactly the 34-line local-SDK baseline: `deprecated_member_use` on `package:flutter/material.dart` (Flutter 3.50.1). Compared by script, identical. No other rule. CI (3.47.7) decides. |
| `make test` | 0 | 920 tests |
| `make check` | 2 | Stops at analyze, for the reason above. |
| `make backend-*` | not run | No backend change. Last run at card 1 of this run: exit 0. |

## Round 1: code-reviewer (P0 0, P1 0, P2 3, all deferred)

1. **Skipped stream event keeps a stale status.** A stream event skipped for a stale status leaves the cached copy (e.g. `preparing`) until the next full fetch. This only happens with a stale backend, and the card asks only for "skipped, not a crash".
2. **Leftover prose.** The comment in `orders_page.dart:489` ("There is no \"ready\" step.") is the only extended-grep hit outside the tests. It is not runtime code, and it fits the card's own grep criterion.
3. **Stale CLAUDE.md.** "Notifications" and the "Contract ahead of code" note still describe `ready`/`delivered` as current. Docs are this card's non-goal, and CLAUDE.md edits need owner approval.

## Security review

`docs/reviews/security-status-finished-shared-cleanup.md`: P0 0, P1 0, P2 0.

## Deferred

- **D1 (code P2-3):** a docs update of CLAUDE.md "Notifications" and the "Contract ahead of code" note. Owner approval needed. Fits `status-finished-docs` (still in `docs/tasks/`).
- **D2 (code P2-1 and security note):** when an event for an id already in the cache fails to parse, `refresh()` or mark the card stale, instead of silently keeping the old copy. Hardening; a candidate for a follow-up card.
- **D3 (code P2-2):** reword the prose comment in `orders_page.dart` in a later touch of that file.
- **D4:** CI on 3.47.7 must confirm that `make analyze` exits 0.
