---
task: qr-static-customer-payment-page
status: passed
p0: 0
p1: 0
---

# Review: qr-static-customer-payment-page

## Change

### Transfer note (`lib/customer/static_transfer_note.dart`)
- `staticTransferNote(items)` builds the note: `quantity name (toppings)` per item, joined by `, `.
- Accents and `đ` are removed (a Vietnamese table, and combining marks are dropped).
- Anything that isn't printable ASCII is dropped; control characters and line breaks become spaces, and whitespace is collapsed.
- At most 50 characters. It cuts at a whole item and adds `...`; if the first item alone is too long, it cuts inside it.
- `plainText` is the cleaning helper.

### New page (`lib/customer/pages/static_qr_payment_page.dart`): `StaticQrPaymentPage`
- **Data:** it watches `OrderRepository`, and reads `GET /payment-info` once when it opens and again on Retry.
- **Screen states:**

  | Order state | What it shows |
  |---|---|
  | not found | `customerPayNotFound` |
  | `cancelled` | plain `customerPayCancelled` |
  | cash | `customerPayCashOrder` |
  | `paid` / `preparing` / `finished` | `customerPayReceived` |
  | `awaiting_payment` | the QR view |

- **QR view, top to bottom** (CLAUDE.md's owner-confirmed layout):
  1. `paymentStaticMessage(formatVnd(order.total))`
  2. the picture
  3. "Tải mã QR"
  4. the note line, selectable, with a copy button that copies only the items
  5. the helper line
  6. the cash hint and the switch-to-cash button
- **Picture:** it is drawn with `BoxFit.contain` and carries the semantics label. Its address comes only from `OrderApiClient.imageUrlForName` (the card says `imageUrlFor`, which only takes a `MenuItem`; see the model card's review). There is no bank text and no `qr_flutter`.
- **Unavailable state:** the info fetch failed, `staticQrImage` is null, absent or a bad name, or the picture failed to load.
  - It shows `customerQrLoadFailed` and Retry.
  - The message, note, copy and switch to cash stay.
  - Download is hidden.
- **Timers:** none, apart from the 15 s request timeouts.
- **Test hook:** an `imageProvider` constructor hook (default `NetworkImage`) lets tests show a loaded picture. The test environment fails every network image, so the menu tests only ever see a failed load.

### Banner (`lib/customer/pages/menu_page.dart`)
A `bank_transfer_static` order in `awaiting_payment` opens `StaticQrPaymentPage`. The old `bank_transfer` still opens `PaymentQrPage`.

### Tests
- **`test/static_transfer_note_test.dart` (8 tests):** the card example, accents, toppings, the cut at 50, exactly 50, a first item over 50, control characters and emoji, always ASCII and at most 50.
- **`test/static_qr_payment_page_test.dart` (29 tests):**
  - the waiting view, with download shown and hidden;
  - no bank text and no `QrImageView`;
  - copy puts exactly the note on the clipboard; a refused clipboard; "copied" is cleared after a status change;
  - download is called once, and its failure text;
  - the message in en and ja;
  - switch to cash: success, a 409 where the order changed, a 409 where nothing changed, a 409 whose re-read hangs (the button comes back), and failure;
  - the paid, preparing, finished, cash and cancelled views, and paid back to awaiting;
  - the unavailable state for: fetch failure (then Retry works), null, absent, a bad name, and an image load error (then Retry);
  - 360 px at text scale 1.0, 1.3, 1.6 and 2.0, with no timers left.
- **`test/menu_page_test.dart`:** a static waiting order opens the static page, and a finished one is not listed.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | **Not passed locally.** Only `deprecated_member_use` on `package:flutter/material.dart` (Flutter 3.50.1). That is the earlier 34 lines plus this card's two new files at their import line, 36 in total. A script compared them with the saved baseline: identical. No other rule. CI (3.47.7) decides. |
| `make test` | 0 | 990 tests |
| `make check` | 2 | Stops at analyze, for the reason above. |

## Round 1: code-reviewer (P0 0, P1 0, P2 6)

1. **409 re-read could hang.** The re-read after a 409 had no timeout, so the cash button could stay disabled.
2. **Copy errors not handled.** The copy button had no error handling.
3. **Loading placeholder.** The loading state uses a spinner, not the menu tile's placeholder (deliberate).
4. **Retry with a real picture untested.** Retry with a real `NetworkImage` after a failure can only be checked in a browser.
5. **Test timing and stale state.** The image-failure test uses wall-clock slices, and `_copied` and `_notice` were never reset.
6. **Gate.** Analyze exited 2.

## Re-review 1 (P0 0, P1 0, P2 2 new)

- **Fixed:**
  - **(1)** the re-read is bounded (`refresh().timeout(15 s)`), and `mounted` is checked afterwards.
  - **(2)** clipboard failures are caught and shown.
  - **(5, part)** a (status, method) snapshot clears `_notice` and `_copied` when the order changes.

  Each fix has a test. The reviewer checked the order of notifications: the switch's own notice can't be cleared by its own repository update.
- **New P2-a:** a successful copy after a refused one leaves the failure line under the cash button. Cosmetic.
- **New P2-b:** the snapshot test checks only the "copied" reset, not the notice reset.

## Deferred

- **D1 (P2-a, P2-b):** give a copy failure its own slot (a snackbar), and extend the snapshot test to the notice.
- **D2 (P2-3):** the loading spinner instead of the tile placeholder is deliberate. The error side follows the card's state 5.
- **D3 (P2-4, P2-5 timing):** the real browser Retry is owner acceptance. The test's wall-clock wait is bounded and follows the existing menu-test pattern.
- **D4:** CI on 3.47.7 must confirm `make analyze` exits 0.

## Unverified (owner acceptance)

- The owner's banking app scans the on-screen picture and the saved file.
- The download works in desktop Chrome and on a phone (iOS Safari especially).
- Retry reloads a picture that was missing and then put back.
- The owner accepts the vi wording.
- The sentence says "vào tài khoản dưới đây", but no account is shown. It is the owner's verbatim text.
