---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: [qr-viewer-l10n-strings, qr-image-share-logic, order-privacy-customer-pages]
---

# No-amount payment page: tap the QR to enlarge it, and save it through the share menu

Planned 2026-12-05 from the owner's request (verbatim): "Let user tap on the QR image to make it easy to see and let them download it directly to iOS or Android images library". Uses the strings from `qr-viewer-l10n-strings` and the save logic from `qr-image-share-logic`. **Do not start until the owner has answered QRV1 to QRV5 (see "Open decisions" at the end), or has said "use the defaults".** Write the answers in a "Decided by the owner" section at the end of this card.

## Why the customer wants the picture in their photos

The customer pays from the banking app on the **same phone** that shows this page, so they can't point the bank app's camera at it. Banking apps can read a QR from a picture in the photo library. So: enlarge to check it, save it, then pick it in the bank app. The page can't put it in Photos by itself (it's a web page, see `qr-image-share-logic`); it opens the phone's share menu, where the customer picks "save".

## Sources

- `lib/customer/pages/static_qr_payment_page.dart`: `_qrView` (the button "Tải mã QR" shown when `canSaveImage`, a url, no failure and not loading), `_qrArea` (the picture in a `ConstrainedBox(maxHeight: 360)`, `BoxFit.contain`, `frameBuilder` spinner, `errorBuilder` -> `_markImageFailed`), `_download` (snackbar `paymentStaticDownloadFailed` on false), the injectable `canSaveImage`, `saveImage` (`SaveImage` typedef), `imageProvider`. **Re-read it before starting**: `order-privacy-customer-pages` rewrites how this page reads the order (`MyOrders` and the order key) first.
- `test/static_qr_payment_page_test.dart`: `open(...)` with `canSave`, `saves`, `imageUrls`, `MemoryImage(png)`, and the existing "fits at 360 px (text x$scale)" test.
- `lib/customer/download/` after `qr-image-share-logic` (`prepareImage`, `saveImage`, `SaveOutcome`, `canShareFiles`).
- `OrderApiClient.imageUrlForName` (the only way to build the picture address).
- CLAUDE.md "Payment by bank transfer" (no-amount transfer: the order of the page's parts is owner-confirmed: the sentence, the QR, the download button, the transfer note), "The no-amount QR is an image", "Trust".

## Goal (default answers)

1. **Tap to enlarge (QRV2 default: a full-screen page with pinch-zoom).** When the picture has loaded (not while loading, not in the unavailable state), tapping it opens a new full-screen page (`Navigator.push` with `fullscreenDialog: true`, a new widget, e.g. `lib/customer/pages/qr_image_viewer_page.dart`):
   - the **same picture**: the page passes the already-checked `url` (from `OrderApiClient.imageUrlForName(_imageName)`) and the same `imageProvider` function; the viewer takes no other address and builds none;
   - a white background, the picture as large as fits with `BoxFit.contain`, inside `InteractiveViewer` (pinch-zoom from 1x to about 4x; no rotation);
   - the title `paymentStaticQrSemantics`, a visible **`commonClose`** button, and the save button (5) when the page shows one; the zoom hint `paymentStaticQrZoomHint` at the bottom;
   - closing: the close button, the app bar back arrow, the Android back button / browser back, and the iOS swipe-back all pop **only the viewer**, back to the payment page (the app uses plain `Navigator`; Flutter web turns browser back into a route pop, as it already does for this page);
   - if the picture fails to load in the viewer: a plain message (`customerQrLoadFailed`) and the close button, nothing else.
   - The viewer is a plain `StatelessWidget` (or a `StatefulWidget` only for the save button's busy flag): no new state class, no `ChangeNotifier`. It does not watch the order: if staff confirm the payment meanwhile, the payment page shows the new state when the viewer is closed.
2. **Make the tap discoverable.** The picture gets a `Semantics(button: true)` with the hint `paymentStaticQrTapToEnlarge`, a click cursor on web, and a short line `paymentStaticQrTapToEnlarge` under it (QRV3 may drop the line). The page's order of parts stays: the sentence, the QR, the download button, the transfer note.
3. **Prepare the picture once it is shown.** When the picture has loaded and the save button is offered, call `prepareImage(url, _imageName!)` once per url (again after Retry), unawaited, ignoring the result. Injectable like `saveImage`, so tests pass a fake. (Why: the phone only opens its share menu while the tap is "fresh"; fetching the file after the tap can make iOS refuse. See `qr-image-share-logic` Goal 3.)
4. **The save button.** Same place, same label (`paymentStaticDownload`, "Tải mã QR", unless QRV3 changes it), same rule for when it shows (`canSaveImage`, url present, not failed, not loading). On tap it calls the injected save with `(url, _imageName!)` and acts on the outcome:
   - `shared`, `cancelled`: nothing (the phone's own menu was the feedback);
   - `downloaded`: a snackbar `paymentStaticSavedToDownloads`;
   - `failed`: today's snackbar `paymentStaticDownloadFailed`.
   - A second tap while one save is running does nothing (busy flag). Say in the review how the button looks while busy.
   - The `SaveImage` typedef changes to return the outcome; the default is the new module's `saveImage`.
5. **The same button in the viewer**, with the same behaviour, the same url and file name, and the snackbar shown in the viewer.
6. **Hint under the button** (`paymentStaticSaveShareHint`) only where the browser can share files (injectable `bool canShareFiles`, default from the module; false on the VM stub), so the hint never promises a menu the browser won't show. Shown on the page and in the viewer.
7. **Security.** The viewer and the save path use only the url the page already checked; no new image source, no cross-origin address, no header on the picture request (never `X-Order-Key`: the picture is public and the image request is not an order route). No order id, key, items or amount reach the viewer.

## Non-goals

- The suspended `payment_qr_page.dart` (QRV4 default: no viewer there).
- Long-press "Save to Photos" on a real HTML `<img>` (QRV1 alternative; would be a separate card).
- Changing the cart, the checkout cards, the menu banner or the restaurant app.
- A new dependency, a router package, any `ChangeNotifier`.
- Double-tap to zoom, rotation, brightness control.

## Tests written with the change

In `test/static_qr_payment_page_test.dart` (adapting `open(...)`; keep every existing test green) and a new `test/qr_image_viewer_page_test.dart` if the viewer is its own file:

- Tapping the loaded picture opens the viewer; the viewer's picture was asked for **the same url** (every entry in `imageUrls` equals `OrderApiClient.imageUrlForName` of the test's picture name).
- While loading and in the unavailable state the picture is not tappable (no viewer opens).
- The close button pops the viewer and the payment page is still there; `tester.binding.handlePopRoute()` (system back) does the same; the app bar back arrow does the same.
- The viewer contains an `InteractiveViewer` with `maxScale > 1`; a two-finger scale gesture changes its transformation (if QRV2 drops pinch-zoom, assert it is absent instead).
- Save on the page and in the viewer: the injected save is called **once** with exactly `(url, <picture name>)`; a double tap during a running save still makes one call.
- Outcomes: `shared` and `cancelled` show no snackbar; `downloaded` shows the downloads text; `failed` shows `paymentStaticDownloadFailed`.
- `canSaveImage: false`: no save button on the page or in the viewer, but the viewer still opens; `canShareFiles: false`: no share hint; `true`: hint shown.
- `prepareImage` is called once with `(url, <picture name>)` after the picture loads, and again after Retry.
- Layout: the payment page **and** the viewer at 360 x 800, text x2.0, in `vi`, `lo` and `ja`: no overflow exception, the close and save buttons are on screen and their labels are not cut. (Extends the existing "fits at 360 px" test, which is Vietnamese only today.)
- No timers left after each test (as the existing tests check).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | new and adapted tests, `make test` exit 0 (gate) |
| The page's order of parts unchanged; only the picture became tappable and the hint line(s) were added | `code-reviewer` + layout test |
| The viewer uses only the page's checked url; no header, no other source | `code-reviewer` (review) |
| `make analyze`, `make format-check`, `make boundaries` | exit 0 (gates) |
| `make check` before archiving | exit 0 |
| Tap, pinch-zoom, close, back / swipe-back on iPhone Safari and Android Chrome; the share menu opens over HTTPS and "save" puts the QR in Photos / Gallery; on `http://customer.local` the download happens instead and the downloads text shows; a bank app reads the saved picture | owner acceptance on real phones: **unverified** until done |

## Security review

Not set: UI only, no endpoint, no parsing, no dependency, no proxy or CI change (the Safety-policy triggers). The reviewer checks Goal 7 and may ask for a `security-reviewer` pass.

## Environment limits

Widget tests run on the Dart VM: no real browser, no share menu, no Photos, no real pinch on a touch screen (the gesture test is synthetic). The Lao and Japanese layout checks use the test font (square boxes), not the real fonts.

## Queue position

- Blocked by `qr-viewer-l10n-strings` (texts), `qr-image-share-logic` (save logic) and `order-privacy-customer-pages` (rewrites this same page and its tests to read `MyOrders` and the order key; running after it avoids a conflicting rewrite).
- Not blocked by `public-site-customer-cart-errors` or the checkout cards: they change the cart and the step before this page, not this page. Not blocked by the text-size cards, but if `text-bigger-bolder-theme` is still queued when this card is ready, prefer running it first so the new 360 px tests are written against the final text sizes (its own stop rule covers the case where it runs later).

## Open decisions (owner) — the full list for this feature

- **QRV1: how the customer saves the QR.** Default: **the phone's share menu (Web Share with files), falling back to today's download.** On iPhone the customer taps "Tải mã QR", then "Save Image" in the menu; on Android, a save or download choice in the menu. On plain `http://` (local) it is always the download. Alternative: **long-press on a real `<img>`.** Flutter web draws pictures on a canvas, so iPhone's "press and hold, Save to Photos" never appears today. Showing a real HTML `<img>` in the viewer (an `HtmlElementView` "platform view") could bring it back, but platform views are known to be fiddly: they sit on top of the Flutter drawing, they fight with pinch-zoom and taps, and they are harder to test (the VM tests can't see them). Could also be added on top of the default later, as its own card. Not chosen silently.
- **QRV2: how the QR is enlarged.** Default: a **full-screen page** with **pinch-zoom** (1x to 4x) and a "Đóng" button; back closes it. Alternatives: a dialog over the page (smaller, no zoom); full-screen without pinch-zoom (then the zoom hint key is skipped).
- **QRV3: wording.** Defaults: the button keeps "Tải mã QR"; a line "Chạm vào mã QR để phóng to" under the picture; the share hint "Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào thư viện ảnh."; after a download "Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó và lưu vào thư viện ảnh."; close "Đóng"; zoom "Dùng hai ngón tay để phóng to hoặc thu nhỏ". Alternatives: rename the button "Lưu mã QR" (then CLAUDE.md changes too, in `qr-viewer-docs`); drop the tap line. The "Nhấn giữ ảnh để lưu" hint only makes sense with the long-press option (QRV1), otherwise it would be untrue.
- **QRV4: the old payment page** (`payment_qr_page.dart`, the suspended QR-with-amount flow). Default: **no change**: it is suspended and its QR is drawn by the app, not a file.
- **QRV5: native app awareness.** Truly "save directly into Photos / Gallery" with no share menu needs a native iOS / Android app (App Store / Play Store, a photo-library permission, new packages such as `gal`, each needing approval). That is a different project, not planned here. Default: accept the share menu as the web's best.

## Decided by the owner (2026-12-07)

The owner asked to run the QR cards and took the card defaults for **QRV1 to QRV5** (recorded in `docs/decisions.md`): QRV1 the phone's share menu (Web Share with files), falling back to today's download; QRV2 a full-screen page with pinch-zoom (1x to 4x) and a "Đóng" button; QRV3 the default wording (the button keeps "Tải mã QR"); QRV4 the old `payment_qr_page.dart` unchanged; QRV5 accept the share menu as the web's best (no native app, no photo-library plugin). The blockers `qr-viewer-l10n-strings`, `qr-image-share-logic` and `order-privacy-customer-pages` are done (the strings card is awaiting its review and commit; its keys are already generated in the tree).
