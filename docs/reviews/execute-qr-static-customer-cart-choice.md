---
task: qr-static-customer-cart-choice
status: passed
p0: 0
p1: 0
---

# Review: qr-static-customer-cart-choice

## Change

All in `lib/customer/pages/cart_page.dart`.

### The suspension switch
- `const offerAmountQrTransfer = false;` is the one named constant for the QS12 suspension. Its doc says that bringing the old flow back also needs:
  - the backend suspension lifted;
  - a separate label for the old tile, since both tiles would read "Chuyển khoản" in Vietnamese.
- `CartPage` gets a `@visibleForTesting offerAmountQr` parameter. It defaults to that constant, so tests can cover the old tile's code path.

### What turns each choice on
- One `fetchInfo` call reads two flags:
  - `_staticQrReady`: a non-empty `staticQrImage`;
  - `_transferEnabled`: the old flow, unchanged.
- Any failure turns both off.
- `_isOffered(method)` decides whether a choice can be picked. A choice that isn't offered falls back to cash, both after the check and again when the order is placed.

### The choices
- Cash.
- "Chuyển khoản", which is `bank_transfer_static`. It is disabled until the static QR is ready, with `customerTransferOff` shown as the reason once the check says it isn't set up.
- The old `bank_transfer` tile, only when `offerAmountQr` is on.

### Placing a static order
- It posts `paymentMethod: bank_transfer_static` with status `awaiting_payment`, then replaces the cart with `StaticQrPaymentPage`.
- The old method still opens `PaymentQrPage`.
- The failed-place message is unchanged.

### Tests (`test/cart_page_test.dart`)
The fake client now takes `staticQr` and `enabled`. The tests cover:
- two choices are shown, the transfer one is the static method, and the constant is false;
- placing a static order posts the right method and status and opens the static page with that order's id;
- with the switch on:
  - three tiles; the old one follows `transferEnabled`, posts `bank_transfer` and opens `PaymentQrPage`;
  - the old tile is disabled when `transferEnabled` is false;
- the static choice is disabled with its reason, and cash still works, when:
  - there is no static QR;
  - there is no static QR but the old transfer is set up;
  - the info call fails;
- a 503 "Static QR transfer is not set up" on a static order keeps the cart and shows the error, and no page opens;
- 360 px at text ×2.0 with two choices.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Identical (by script) to the saved 36-line local-SDK baseline: `deprecated_member_use` on `package:flutter/material.dart`, Flutter 3.50.1. No other rule. CI (3.47.7) decides. |
| `make test` | 0 | 994 tests (final, after the fixes) |
| `make check` | 2 | Stops at analyze, for the reason above (final candidate). |
| `make backend-analyze` | 0 | Run separately, because `make check` stops before it. |
| `make backend-test` | 0 | 1010 tests |

## Round 1: code-reviewer (P0 0, P1 0, P2 4)

1. A test name said the switch was "off" when it was on.
2. The 503 test still answered with the old flow's error text.
3. The "fall back to cash" guards can't be reached with one fetch per cart open. The card's "returns to cash" requirement is met by the disabled-tile tests.
4. With the switch on, two tiles would both read "Chuyển khoản".

## Re-review 1 (P0 0, P1 0, P2 0 new)

Fixed:
- (1) the test is renamed;
- (2) the 503 test uses "Static QR transfer is not set up", checks the posted method, and checks that no payment page opened;
- (4) a note in the constant's doc.

(3) is carried over as deferred.

## Deferred

- **D1 (P2-3):** the guards that move the choice back to cash protect against a later change that re-fetches the info; today nothing can reach them. Add a test if that ever ships.
- **D2:** a separate label for the old tile before `offerAmountQrTransfer` is turned back on (noted in the code).
- **D3:** CI on 3.47.7 must confirm `make analyze` exits 0.

## Unverified (owner acceptance)

The two choices are readable on a real phone.
