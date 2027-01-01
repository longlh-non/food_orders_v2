# Translations (ARB files)

One file per language: `app_vi.arb` (template, defines keys and placeholders),
`app_en.arb`, `app_zh.arb` (Simplified), `app_lo.arb`, `app_es.arb`,
`app_fr.arb`, `app_ru.arb`, `app_de.arb`, `app_ko.arb`, `app_ja.arb`.
The `app_localizations*.dart` files are generated from them by
`flutter gen-l10n` (runs on `flutter pub get`, `flutter run`, `flutter test`);
do not edit them by hand. Every language must have the same keys
(`test/shared/arb_completeness_test.dart`).

## Wording status (owner decision LANG5, 2026-11-23)

- `vi`: the Vietnamese the owner already accepted, copied verbatim. Strings
  that appeared after that acceptance (menu editor, export dialog, payment
  buttons) were drafted by the same translation pass; owner acceptance of
  them is pending (unverified). Strings added later have their own section
  below with their status; the newest is "Two-column orders screen".
- `en`: restored from the old English where git history had it (orders page,
  export dialog, staff login, status labels, titles); everything else is
  redrafted, not restored (menu editor, payment texts, new strings).
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts.
  **Unverified wording**: no fluent reader has checked them. Lao and the plural
  forms of Russian need particular care.

## Customer app strings (customer-l10n-wiring)

58 `customer*` keys (menu page, cart, add dialog, payment page) were added to
all 10 files. The customer UI was already hardcoded Vietnamese when they were
written, and the old English was no longer in git, so:

- `vi`: the existing hardcoded text, verbatim.
- `en`: redrafted from the Vietnamese, not restored.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified** (same caveat as above). Plural messages (`customerCartPriceChanged`,
  `customerCartRemoved`) have `one`/`other` for en, es, fr, de; `one`/`few`/`many`/`other`
  for ru; only `other` for vi, lo, ja, zh, ko.
- Order status and payment method names reuse the `status*` / `payment*` keys.

## Menu add form (restaurant-menu-add-form)

16 `menuAdd*` / `menuFull` keys (add button tooltip, the form's title, labels,
field errors, "duplicate", "menu full", the "Added: {name}" snack bar and the
confirm button) were added to all 10 files. The category names reuse the
`customerCategory*` keys; cancel, price and save-failed texts are reused too.

- `vi`: written by the agent in plain Vietnamese, in the style of the existing
  menu editor texts. **Pending owner acceptance.**
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified** (no fluent reader has checked them). No plural messages were
  added, so Russian needed no `few`/`many` forms.

## Status "served" and staff status keys (status-finished-shared)

11 keys were added to all 10 files: `statusFinished`, `orderMarkFinished`,
`orderCheckPaidNote`, `orderCancel`, `orderCancelConfirm`,
`orderCancelPaidNote`, `orderCancelFinalNote`, `orderChangeStatus`,
`orderChangeStatusFinishedNote`, `orderChangeStatusNotAllowed`,
`orderChangeStatusCancelled`. The restaurant orders page uses them
(status-finished-restaurant), except the three that are unused since
`restaurant-confirm-payment-popup` (see its section below).

- `vi`: `statusFinished` ("Đã phục vụ"), `orderMarkFinished` ("Đánh dấu đã phục vụ")
  and `orderCheckPaidNote` ("Vui lòng kiểm tra nếu đơn hàng đã được thanh toán")
  are the owner's exact words; the other 8 `vi` keys are agent drafts,
  **pending owner acceptance**.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified** (no fluent reader has checked them). No plural messages.

## Staff login screen, logout and the export password note (staff-login-l10n)

9 keys were added to all 10 files: `staffLoginButton`, `staffLoginBusy`,
`staffDeviceLabelLabel`, `staffDeviceLabelHint`, `staffLoginDisabled`,
`staffLoginFailed`, `staffLogout`, `staffSessionEnded`, `exportPasswordNote`.
The restaurant login screen, the logout button and the export dialog use them
(staff-login-restaurant). The
screen's title and the login form's ID/password fields reuse the existing
`staffLoginTitle`, `staffIdLabel` and `staffPasswordLabel` keys; wrong
credentials and the 429 lockout reuse `staffWrongCredentials`,
`tooManyTriesLater` and `tooManyTriesWait`.

- `vi`: agent drafts in the style of the existing staff-login texts,
  **pending owner acceptance**.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified** (no fluent reader has checked them). No plural messages.

## No-amount QR transfer (qr-static-l10n-strings)

10 keys were added to all 10 files: `paymentBankTransferStatic`, `statusPaid`,
`paymentStaticMessage` (`{amount}`, already formatted with `formatVnd`),
`paymentStaticDownload`, `paymentStaticDownloadFailed`,
`paymentStaticAwaitingStaff`, `paymentStaticQrSemantics`,
`paymentStaticReference` (`{items}`), `paymentStaticReferenceCopy`,
`paymentStaticReferenceCopied`. The cart, the no-amount payment page
(`static_qr_payment_page.dart`) and the restaurant orders page use them
(qr-static-customer-*, qr-static-restaurant-orders).

Reused instead of new keys (same meaning): `customerQrLoadFailed` and
`commonRetry` (the QR image is missing or failed to load),
`customerPayReceived`, `customerPayCashOrder`, `customerPayCancelled`,
`customerBackToMenu`, `customerSwitchToCash`, `customerCashHint`,
`customerPayActionFailed` (the payment page's other states). There are no
bank, account or account-holder labels for this option.

- `vi`: `paymentStaticMessage` is the owner's sentence, verbatim.
  `paymentBankTransferStatic` copies `paymentBankTransfer` ("Chuyển khoản").
  Everything else (`statusPaid` "Đã thanh toán", "Tải mã QR", the helper line,
  the transfer-note texts) is an agent draft. **Pending owner acceptance.**
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified** (no fluent reader has checked them). No plural messages.

## Customer texts for menu changes, too many orders, busy transfer and lost orders (public-site-l10n-strings)

4 keys were added to all 10 files: `customerOrderMenuChanged` (cart, 409),
`customerOrderTooMany` (cart, 429), `customerTransferBusy` (cart, 503 when
too many transfer orders are unpaid) and `customerOrderNotFoundHere` (payment
pages, 404 for an order key this browser holds). The cart uses the first three and the payment pages the last
(public-site-customer-cart-errors, order-privacy-customer-pages).

`customerPayNotFound` ("Không tìm thấy đơn hàng.") was **not** reused for
`customerOrderNotFoundHere`: the new text also says the order is not on this
device and tells the customer to ask the shop.

- `vi`: agent drafts, accepted as defaults by the owner on 2026-12-04 (PS-19)
  and still to be checked when the owner sees them in the app.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages.

## Removed with `ready` / `delivered` (status-finished-shared-cleanup)

`statusReady`, `statusDelivered`, `orderMarkReady` and `orderMarkDelivered`
were deleted from all 10 files: the two statuses no longer exist (schema step
9 turned them into `preparing` and `finished`; the app skips them if a stale
server still sends one).

## What changed after a refused order (public-site-customer-cart-errors, PAYUI14)

4 keys were added to all 10 files, used by the cart after a 409 to say **what**
changed (owner decision PAYUI14, 2026-12-06): `customerOrderMenuChangedDetail`
(a heading ending in a colon; the lines follow), `customerChangeSoldOut`
(`{name}`: an item sold out or no longer on the menu), `customerChangePrice`
(`{name}`, `{from}`, `{to}`; both prices already formatted with `formatVnd`,
and `{name}` may be a dish or a topping) and `customerChangeToppingGone`
(`{name}`: a topping gone, or not allowed on its dish any more). Each line is
shown after a bullet the app adds. If the app can't tell what changed, the
cart keeps the older generic `customerOrderMenuChanged`.

- `vi`: agent drafts, awaiting owner acceptance. The examples are the owner's
  ("Xôi thịt đã hết", "giá Xôi thịt đổi từ ... → ...", "Thêm chả không còn").
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. Formal register in `de` and `es`, natural text in `lo`, `ja`,
  `zh` and `ko`. No plural messages. `fr` uses a typographic apostrophe
  (`’`) so ICU quoting is not triggered.

## Checkout: payment picker and order confirmation (checkout-l10n-strings)

9 keys were added to all 10 files: `customerPayMethodTitle`,
`customerPayTransferVietQr`, `customerChooseMethodFirst`,
`customerCheckoutButton`, `customerConfirmTitle`, `customerConfirmPay`,
`customerConfirmBack`, `customerConfirmName` (`{name}`) and
`customerConfirmLine` (`{quantity}` int, `{name}` String). The cart's payment
picker and the order confirmation screen will use them
(`checkout-payment-method-picker`, `checkout-confirm-page`); no widget uses
them yet. Owner decisions PAYUI1, PAYUI2, PAYUI9 and PAYUI10 (2026-12-07):
"Chuyển khoản VietQR" is today's no-amount QR transfer and is a customer-only
key, so `paymentBankTransferStatic` (shown by the restaurant) is unchanged;
`customerConfirmName` is included.

`customerCheckoutButton` and `customerConfirmPay` are both "Thanh toán" in `vi`
on purpose (separate keys so a language can tell them apart). No existing key
said the same, so none was reused for them; `customerPlaceOrder` was removed
by `checkout-confirm-page` (see the next section).

- `vi`: agent drafts using the owner's words from the request, awaiting
  owner acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. Formal register in `de` and `es`, natural short text in the
  others; "VietQR" is kept as written. No plural messages. The `×` in
  `customerConfirmLine` is plain text.

## Price or item changed before paying (checkout-confirm-page, PAYUI14)

3 keys were added to all 10 files: `customerConfirmChangedTitle` (a heading
ending in a colon; the same bullet lines as the 409 list follow it),
`customerConfirmChangedTotal` (`{total}`, already formatted with `formatVnd`)
and `customerOrderTotalDiffers` (`{total}` is the server's total, `{confirmed}`
the one the customer confirmed; both already formatted). The first two are
shown on the confirmation screen when the menu changed since the customer chose
(owner decision PAYUI14, 2026-12-06: no permanent note, explain only a real
difference); the third is a SnackBar after the order was accepted at a different
total. The per-line texts are the existing `customerChangeSoldOut`,
`customerChangePrice` and `customerChangeToppingGone`. `customerPlaceOrder`
("Đặt hàng") was removed from all 10 files (PAYUI15): nothing uses it.

- `vi`: agent drafts, awaiting owner acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. Formal register in `de` and `es`. No plural messages; no
  apostrophes (so no ICU quoting issue in `fr`).

## Enlarged QR view and saving the QR to the phone (qr-viewer-l10n-strings)

5 keys were added to all 10 files, with no placeholders:
`paymentStaticQrTapToEnlarge`, `paymentStaticQrZoomHint`, `commonClose`,
`paymentStaticSaveShareHint` and `paymentStaticSavedToDownloads`. The static QR
payment page and the enlarged QR page will use them (`qr-static-viewer-page`);
no widget uses them yet. Owner decisions QRV1 to QRV3 (2026-12-07): the save
goes through the phone's share menu (Web Share with files), then the browser
download, so there is **no** long-press key; pinch-zoom is kept, so the zoom
hint is added. `paymentStaticDownload` ("Tải mã QR") and every other existing
text are unchanged. No existing key said "Đóng" / "Close", so `commonClose` is
new.

The share-menu wording on the phone (for example iOS "Save Image") is the
phone's own, in the phone's language. The texts never quote a menu label as if
it were exact; the `@key` descriptions in `app_vi.arb` say so for translators.

- `vi`: agent drafts from the card, awaiting owner acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. Formal register in `de` and `es`, natural short text in the
  others. `fr` uses the typographic apostrophe.

## Cash order waiting for confirmation (orders-cash-awaiting-payment-clients)

2 keys were added to all 10 files: `customerCashOrderPlaced` (placeholder
`name`; the thank-you after a cash order, which says the shop will confirm the
payment) and `orderConfirmCashReceived` ("Đã nhận tiền mặt", the staff button
on an unpaid cash order; interim, unused since
`restaurant-confirm-payment-popup`). `customerOrderPlaced` was removed from all 10 files: only the old cash
thank-you used it.

- `vi`: agent drafts, awaiting owner acceptance ("Đã nhận tiền mặt" is the
  card's wording).
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages, no apostrophes.

## Two-column orders screen (orders-split-l10n-strings)

5 keys were added to all 10 files: `ordersColumnHandled`,
`ordersColumnWaiting`, `ordersHandledEmpty`, `ordersWaitingEmpty` and
`ordersWaitingCountSemantics` (placeholder `count`, a plural message: the
screen-reader label of the red count circle). The restaurant orders page uses
them (`orders-split-restaurant-layout`).

- `vi`: agent drafts from the card, awaiting owner acceptance, except
  `ordersColumnHandled` ("Đơn đã nhận") and `ordersHandledEmpty` ("Chưa có đơn
  nào đã nhận."), which the owner chose on 2026-12-30 (the card's drafts said
  "đang xử lý"), because the column also lists served and cancelled orders.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. The plural has `one`/`other` for en, es, fr, de;
  `one`/`few`/`many`/`other` for ru; only `other` for vi, lo, ja, zh, ko.

## Unpaid order card and its popups (restaurant-confirm-payment-popup)

12 keys were added to all 10 files: `orderPaymentReceived`,
`orderCancelThisOrder`, `orderCancelQuestion`, `commonYes`, `commonNo`,
`orderPaymentReceivedQuestion` (`items`, `total`, `customer`),
`orderMoveToStatus` (`status`), `orderCustomerNameMissing`,
`orderStatusChangeQuestion` (`from`, `to`), `orderSwitchPaymentMethod`,
`orderSwitchMethodQuestion` (`current`, `other`) and
`orderSwitchStaticNotSetUp`. The restaurant orders page uses them.

No code uses these older keys any more; removing them is a follow-up:
`orderConfirmTransferReceived`, `orderConfirmCashReceived`,
`orderCancelConfirm`, `orderCheckPaidNote`, `orderChangeStatusFinishedNote`.

- `vi`: the owner's own words for the cancel question, "Có" / "Không", "Đã nhận
  thanh toán", "Hủy đơn này" and the method question; the rest (the last
  sentence of the payment popup, "Đổi phương thức thanh toán", "không rõ tên",
  the status question, the missing QR text) are drafts awaiting owner
  acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages.

## The shop changed the payment method (orders-switch-method-customer-banner)

2 keys were added to all 10 files: `customerOrderNowTransferSnack` and
`customerOrderNowCashSnack` (`id`, the last 4 characters of the order id). The
customer's menu page shows them in a snackbar when staff switch an unpaid
order between cash and bank transfer.

- `vi`: agent drafts, awaiting owner acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages.

## No new order while a transfer is unpaid (unpaid-order-blocks-new-order)

2 keys were added to all 10 files: `customerUnpaidBlocksOrder` (the notice in
the cart) and `customerUnpaidOpenPayment` (its button).

- `vi`: the notice is accepted by the owner (2026-12-31); the button "Mở trang
  thanh toán" is an agent draft, awaiting acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages.

## Amounts of toppings and drinks (add-food-dialog-amounts)

5 keys were added to all 10 files: `customerChangeDish` (under a dish in the
cart, instead of a pencil), `customerIncreaseAmount`,
`customerDecreaseAmount` (the dialog's plus and minus), `customerToppingLimit`
and `toppingAmountEach` ("mỗi phần", both apps). `customerDishPrice` was
removed: the dialog shows no total any more.

- `vi`: "Chỉnh sửa món ăn" is the owner's wording (accents added); the others
  are agent drafts, awaiting owner acceptance.
- `en`: drafted.
- `zh`, `lo`, `es`, `fr`, `ru`, `de`, `ko`, `ja`: machine-quality drafts,
  **unverified**. No plural messages.

## Where to record a review

The per-language sign-off table is the "Language review log" in
`docs/runbook-local.md` (section 4c). As of 2026-12-03 none of the keys in the
sections "Status "served" and staff status keys", "Staff login screen, logout
and the export password note" and "No-amount QR transfer" has been reviewed in
any language: the `vi` agent drafts await owner acceptance (except the owner's
own sentences named in those sections), `en` is agent-drafted, and the other 8
are machine drafts; all **unverified**.
