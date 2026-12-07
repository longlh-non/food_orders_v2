---
task: qr-static-viewer-page
status: passed
p0: 0
p1: 0
---

# Review: qr-static-viewer-page (code-reviewer)

No security review set (UI only: no endpoint, parsing, dependency, proxy or CI change); the reviewer checked Goal 7 explicitly. Owner go-ahead with the card defaults QRV1 to QRV5 on 2026-12-07, recorded on the card and in `docs/decisions.md`.

## Changed paths

- `lib/customer/pages/qr_image_viewer_page.dart` (new): `QrImageViewerPage` (full-screen, white, `InteractiveViewer` 1x to 4x with no rotation, title `paymentStaticQrSemantics`, a visible `commonClose`, the zoom hint; a load failure shows `customerQrLoadFailed` and the close button only) and the shared `QrSaveControls` (the save button, its busy look, the outcome snackbars and the share hint), keyed by the attempt so Retry resets it.
- `lib/customer/pages/static_qr_payment_page.dart`: the loaded picture is tappable (`Semantics(button: true)` with the hint, a click cursor, the line `paymentStaticQrTapToEnlarge` under it) and opens the viewer with `fullscreenDialog: true`; `prepareImage` runs once per loaded picture and again after Retry, unawaited; the save button uses the share module and acts on the outcome (`shared` and `cancelled` nothing, `downloaded` the downloads snackbar, `failed` today's failure snackbar); the share hint shows only where the browser can share files. The `SaveImage` typedef returns `Future<SaveOutcome>`. The order of parts is unchanged.
- `lib/customer/download/image_save_stub.dart` and `image_save_web.dart`: a public `canShareFiles` getter (stub false; web true only on a secure page whose browser has a `navigator.canShare` function; any throw means false). The per-file `canShare({files})` check at save time is untouched. The page's default uses it.
- Tests: `test/qr_image_viewer_page_test.dart` (new, 27 tests), `test/customer/image_save_default_test.dart` (new), `test/static_qr_payment_page_test.dart` (adapted).
- For `material-ui-migration`: one new `deprecated_member_use` ignore in `qr_image_viewer_page.dart`, one in the new viewer test (it matches `l10n_app.dart`).

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`. The working tree held the unfinished checkout confirmation card while this one was finished, so the whole-tree gates were red for that card's reasons (the cart referred to the removed "Đặt hàng" text). This card's final checks ran on a clean copy of HEAD with only this card's files applied.

| Command | Exit | Log |
|---|---|---|
| the viewer's own tests (66), then with the share-hint getter (114 across seven test files), `dart analyze` on the viewer and download files, and a throwaway web build importing `image_save.dart` | 0 | `qr3-*.log`, `qr3b-*.log` |
| `make check` on a clean copy of HEAD plus this card's files (app +1261, backend +1166) | 0 | `qr3-final-check.log` |
| `make check` on CI's pinned Flutter 3.47.7, same copy | 0 (+1261, backend +1166) | `qr3-pin-check.log` |

## Findings: P0 0, P1 0, P2 7

- **P2-1 (fixed):** the doc comment on the page's `canShareFiles` still said "defaults to false". Now it describes the module default.
- **P2-2 (accepted, unverified):** on iOS a `fullscreenDialog` route has no swipe-back and shows an X, not a back arrow; the visible "Đóng" button is the reliable way to close. Browser back on Flutter web with a plain `Navigator` is for the owner to check in a real browser. Drop `fullscreenDialog` if swipe-back matters.
- **P2-3 (deferred):** the tap line appears one frame after the picture (a small one-line jump of the button below it), and `_onPictureShown` queues a no-op post-frame callback on every `frameBuilder` call. **Follow-up:** return early once loaded, and reserve the line's space.
- **P2-4 (deferred):** the viewer's save and close buttons do not scroll; on a landscape phone (about 360 px tall) at text x2.0 the fixed parts may exceed the height. There is no spinner while the picture loads in the viewer, and the snackbar overlays the bottom buttons for a few seconds (the X in the app bar stays reachable). **Follow-up:** make the bottom block scroll, or test a small height.
- **P2-5 (accepted):** the layout test proves "no overflow exception and both screens build at 360 px, x1.0 and x2.0, in `vi`, `lo`, `ja`"; the "buttons inside the screen" check is nearly vacuous (stretched buttons are always inside), and the test font draws square glyphs, so it says nothing about real Lao or Japanese widths. The pinch test only shows `InteractiveViewer` reacts to a synthetic two-pointer scale.
- **P2-6 (deferred):** `GestureDetector` is not keyboard-focusable on web (an `InkWell` would be); the semantic hint and the visible line carry the same text, so a screen reader reads it twice; if a browser never settles the share promise the button stays busy until Retry (no timeout; unverified). **Follow-up.**
- **P2-7 (accepted, unverified):** the web `canShareFiles` getter returns true wherever `canShare` exists, even if file sharing is not supported there; the hint may then promise a menu that falls back to the download, and the downloads snackbar covers it.

Confirmed by the reviewer: every goal is met; the viewer receives only the url, file name, image provider and injected functions, with no order id, key, item or amount and no header on the picture request; the url is built only by `OrderApiClient.imageUrlForName`; no page imports `package:web`; a viewer closed mid-save touches no disposed state and shows no snackbar; the page's earlier behaviour is preserved; `imageUrls.single` to `imageUrls.first` is a small weakening, but the line above it still asserts every recorded url equals the checked one, and the `NetworkImage` provider compares equal so there is no second fetch.

## Decisions made during the work

- **`QrSaveControls` is public in the viewer file,** so the page and the viewer share one busy flag, one snackbar path and one hint, with no new state class.
- **The viewer hides the save button and the hints after a load failure,** as the card says ("nothing else").
- **The viewer's hints sit in a scroll area capped at 35% of the height,** with the save and close buttons below it (a first version put the buttons inside the scrolling area and the 360 px x2.0 test showed them pushed off screen).
- **Tap and prepare use `frameBuilder` plus a post-frame callback,** because the card requires "not tappable while loading"; the cost is one extra `setState` after the first draw.
- **The busy look:** the button is disabled, its download icon becomes an 18 px spinner and the label stays.
- **`canShareFiles` default:** the executor first left it false (the module had no public answer) and stopped; a follow-up added the module getter and one line in the page.
- **`prepareImage` and `canShareFiles` are injectable** like `saveImage`, so tests pass fakes.

## Unverified

- The share menu opening on iPhone Safari and Android Chrome over HTTPS, and "save" putting the QR in Photos or the Gallery; on `http://customer.local` the download and the downloads text.
- Pinch-zoom with real fingers; browser back and iOS swipe-back from the viewer; real Lao, Japanese and Chinese glyphs in the buttons; a screen reader on the tap line.
