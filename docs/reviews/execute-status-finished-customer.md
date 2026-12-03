---
task: status-finished-customer
status: passed
p0: 0
p1: 0
---

# Review: status-finished-customer

## Change

The banner filter and the payment-page branch already knew `finished` from `status-finished-shared`. This card finishes the customer side.

- **`lib/customer/pages/menu_page.dart`:** the doc comments now say "ended = `finished` or `cancelled`", and that a cash order staff moved to `awaiting_payment` opens nothing. The legacy `delivered` exclusion stays until the cleanup card removes the value.
- **`lib/customer/pages/payment_qr_page.dart`:**
  - The received branch is `preparing` and `finished`. The legacy `ready`/`delivered` cases stay in a separately labelled branch, because the `switch` must cover every value until `status-finished-shared-cleanup` deletes them.
  - After review: a cash order in `awaiting_payment` now shows the plain cash view, not the endless "checking" spinner.

Tests:
- `menu_page_test`:
  - `finished` and `cancelled` orders leave the banner, and `preparing` stays; a live order that turns `finished` empties it.
  - A cash `awaiting_payment` order is listed as "Chờ thanh toán" and opens nothing.
- `customer_l10n_test`: the `preparing` → `finished` snackbar reads "Đơn #1234: Đã phục vụ" (vi) and "Order #1234: Served" (en). This replaces the old `ready` test.
- `payment_qr_page_test`:
  - A transfer order going `preparing` → `finished` still shows the received view.
  - A cash order moved back to `awaiting_payment` shows the cash view, with no spinner and no QR.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Exactly 32 `deprecated_member_use` infos on `package:flutter/material.dart`, from the local Flutter 3.50.1. A script compared them (rule and file) with the baseline saved at card 1: identical. No other rule fired. CI (3.47.7) decides. |
| `make test` | 0 | 888 tests (after the fixes) |
| `make check` | 2 | Stops at `analyze`, for the reason above. |
| `make backend-*` | not run | No backend change; it last ran at card 1, exit 0. |

## Round 1: code-reviewer (P0 0, P1 0, P2 3)

Every Goal bullet and every listed test was covered, and the logic is correct for every status, including a stale tab.

1. An already-open payment page spun forever on a cash order that staff moved to `awaiting_payment`.
2. The cash-banner test relied on the default payment method.
3. Process: analyze exits 2, and `make check` had not yet run.

## Re-review 1 (P0 0, P1 0, P2 0 new)

- **P2-1 fixed:** a cash branch at the top of the `awaiting_payment` case, plus a test. The reviewer confirmed it can't affect the transfer QR, checking or expired flows, the 2-second recheck, or timer cleanup.
- **P2-2 fixed:** the test sets `PaymentMethod.cash` explicitly.
- **P2-3:** recorded in the Gates table above.
- **Observation for `qr-static-customer-payment-page`:** `payment_qr_page.dart` would show the checking spinner for a `bank_transfer_static` order in `awaiting_payment`, and the cash text once one is `preparing` or `finished`. The banner sends static orders to the new page, so this page should never see them. That card should check it.

## Deferred

- CI on Flutter 3.47.7 must confirm `make analyze` exits 0.

## Unverified (owner acceptance)

How the banner and snackbar read on a real phone.
