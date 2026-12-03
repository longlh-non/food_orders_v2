---
task: qr-static-shared-model-client
status: passed
p0: 0
p1: 0
---

# Review: qr-static-shared-model-client

## Change

### Models (`lib/shared/models/order.dart`)
- `OrderStatus` is now `awaiting_payment, preparing, paid, finished, cancelled`.
- `PaymentMethod` is now `cash, bank_transfer, bank_transfer_static`.
- The doc comments and the Vietnamese `label` cases are updated.
- `expiredUnpaid` and `renewableUntil` stay limited to `bank_transfer`. A static order never expires, even if a due date arrives.
- No `isTransfer` helper was added. Call sites use `!= PaymentMethod.cash` inline (invariant 6).

### Labels (`lib/shared/localized_labels.dart`)
- `paid` uses `statusPaid`; `bank_transfer_static` uses `paymentBankTransferStatic`.

### Image addresses (`lib/shared/api/order_api_client.dart`)
- New `imageUrlForName(String?)`. It returns `/api/images/<name>` only for a name that matches `menuImageName`; anything else gives null.
- `imageUrlFor(MenuItem)` now delegates to it.
- It lives in shared code because the customer payment-page card has to turn a `String` (`staticQrImage`) into an address, and `imageUrlFor` only takes a `MenuItem`.

### `staticQrImage` (`lib/customer/api/payment_client.dart`)
- `PaymentInfo.staticQrImage` is read independently of `transferEnabled`.
- It keeps the value only if it is a valid picture name. Anything else becomes null: absent, JSON null, a non-string, or a bad name. A bad value never throws and never touches the old transfer fields.

### Payment page (`lib/customer/pages/payment_qr_page.dart`)
- `paid` joins the "settled" branch.
- That branch now shows "received" for any non-cash method, so a static order no longer reads "cash".

### Exhaustive switches
- **`OrderStatus`:** `order.dart` `label`, `localized_labels.dart` `localized`, and `payment_qr_page.dart` `_body`. All updated.
- **`PaymentMethod`:** `label` and `localized`. Both updated.
- **Not exhaustive:** `orders_page._nextStatus` (`_ => null`) and `allowedTargets` (an explicit list). Neither handles `paid` yet; restaurant behaviour for `paid` and static orders belongs to `qr-static-restaurant-orders`.
- The repository and client have no local check on the payment method.

### Tests
- **New file `test/qr_static_model_test.dart`** (12 tests):
  - a static order parses and serialises; an unknown method still throws;
  - a static order never expires;
  - `paid` survives a JSON round trip;
  - the list parser skips an unknown status;
  - the stream skips one order it can't parse and still delivers the next `paid`/static one (the note's request);
  - labels exist in vi, en and all 10 languages;
  - `imageUrlForName` accepts good names and rejects bad ones;
  - the repository merges a live `awaiting_payment` → `paid` update with exactly one notification.
- **`test/payment_client_test.dart`, `staticQrImage` group:**
  - present while `transferEnabled` is false;
  - present together with the old fields;
  - absent, and JSON null;
  - 17 hostile values, all of which become null.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** The output is identical, by script, to the 34-line local-SDK baseline: `deprecated_member_use` on `package:flutter/material.dart` (Flutter 3.50.1). No other rule. CI (3.47.7) decides. |
| `make test` | 0 | 952 tests |
| `make check` | 2 | Stops at analyze, for the reason above. |
| `make backend-*` | not run | No backend change. They last ran at card 1 of this run and exited 0. |

## Round 1: code-reviewer (P0 0, P1 0, P2 5)

1. The "notifies once" assertion could not fail: it ran inside the first notification.
2. CLAUDE.md says `imageUrlFor(...)` for the static QR, but the helper that takes a name is `imageUrlForName`.
3. The backend leaves `staticQrImage` out when it isn't set up, while CLAUDE.md says the key is "always present … or null". The client handles both.
4. Now that static and `paid` orders parse, the restaurant screen shows them with gaps, and a comment in `order_status_dialogs.dart` ("`paid` doesn't exist yet") is stale. All of this belongs to `qr-static-restaurant-orders`, which already lists it. The restaurant is outside this card's scope.
5. Process: analyze exits 2 (see Gates).

## Security review

See `docs/reviews/security-qr-static-shared-model-client.md`: P0 0, P1 0, P2 0.

## Re-review 1 (P0 0, P1 0, P2 1 new)

- **P2-1 fixed:** `pumpEventQueue()` now runs before the count is checked, so a second notification would be caught. The reviewer confirmed the check can now fail.
- **New P2-6:** that test adds two listeners to the `OrderRepository` singleton and never removes them. This is harmless today. Deferred.
- **Still untidy:** the singleton's SSE subscription isn't cancelled at teardown, because `OrderRepository` has no public way to cancel it. Recorded as deferred.

## Deferred

- **D1 (P2-2):** CLAUDE.md "GET /payment-info" and "No-amount transfer" should name `OrderApiClient.imageUrlForName` for the static QR. CLAUDE.md edits need owner approval, so this goes to `qr-static-docs`.
- **D2 (P2-3):** decide between the backend sending `'staticQrImage': null` and the API table saying "absent or null". This belongs to the backend or docs owner.
- **D3 (P2-4):** `qr-static-restaurant-orders` must ship in the same release. It covers:
  - the `DH…` line shown on static cards;
  - `paid` in the badge and the main button;
  - the chime;
  - the picker targets;
  - the stale comment in `order_status_dialogs.dart`.

  Settle the chime rule for `paid` first: that card's line 25 and CLAUDE.md "Notifications" disagree.
- **D4 (P2-6 and the subscription):** clean up the test listeners, and add a test-only cancel hook to `OrderRepository` if one becomes wanted.
- **D5:** CI on 3.47.7 must confirm `make analyze` exits 0.

## Unverified

Nothing in this card needs a browser. The real image load through `/api/images` belongs to the payment-page card.
