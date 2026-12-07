---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: []
---

# Save the QR picture through the phone's share menu (Web Share with files), falling back to today's download

Planned 2026-12-05 from the owner's request (verbatim): "Let user tap on the QR image to make it easy to see and let them download it directly to iOS or Android images library". This card is the **save logic only** (no widget change); the page uses it in `qr-static-viewer-page`. Assumes QRV1 = the default (Web Share with files, then download). **Do not start until the owner has answered QRV1, or has said "use the defaults".** Write the answer in a "Decided by the owner" section at the end of this card.

## What is and isn't possible (read this first)

The customer app is a **web page in the phone's browser**, not an app from the App Store or Play Store. A web page **cannot write straight into Photos (iOS) or the Gallery (Android)**; only a native app with the photo-library permission can. Packages such as `image_gallery_saver` or `gal` are native-app plugins: they need the owner's approval as a new dependency (invariant 5) and **would not work on the web at all**. This card adds **no dependency**.

What a web page can do: hand the picture file to the phone's **share menu** (the Web Share API, `navigator.share({files: [...]})`, reached through `package:web`, already a dependency). On iPhone Safari that menu has "Save Image", which puts it in Photos; on Android Chrome it offers saving or sending it (exact choices depend on the phone and its apps). The customer still taps one more button in the phone's own menu. Where sharing files isn't available (some browsers, desktop, and **any page served over plain `http://`**, such as local `http://customer.local`, which isn't a "secure context", like the clipboard case already in this project), the app falls back to today's download into the browser's downloads.

Whether the picture really lands in Photos or the Gallery on real phones is **owner acceptance, unverified**: agents can't run iOS or Android.

## Sources

- `lib/customer/download/image_download.dart` (conditional export), `image_download_web.dart` (`canSaveImage`, `saveImageFile`, the Blob-and-link `_save`), `image_download_stub.dart`, `image_download_logic.dart` (`downloadImage`: same-origin check, fetch, `_trustedImageTypes`, `_resolveMime`, "never throws"), `image_download_rules.dart` (`isSameOriginImagePath`, `mimeForFileName`).
- `lib/customer/clipboard/` (`copy_text_logic.dart` + `copy_text_web.dart`): the same pattern of a pure, VM-testable logic file with the browser calls injected.
- Tests: `test/image_download_logic_test.dart`, `test/image_download_rules_test.dart`, `test/image_download_test.dart`, `test/customer/copy_text_logic_test.dart`.
- CLAUDE.md "Payment by bank transfer" (no-amount transfer, the "Tải mã QR" and "Download" bullets), "The no-amount QR is an image", "Trust".
- `pubspec.yaml`: `web: ^1.1.0`, `http`. No change to it.

## Goal

1. **One checked fetch, shared by download and share.** In `image_download_logic.dart`, pull the checks and the fetch out of `downloadImage` into one function, e.g. `Future<CheckedImage?> fetchCheckedImage(String imageUrl, String fileName, {fetch})`, returning the bytes **exactly as served**, the file name and the resolved type, or null. It keeps every rule `downloadImage` has today (same-origin `/api/images/<name>` only, `mimeForFileName`, non-200 / empty / network error = null, the server's type trusted only if it is one of png / jpeg / webp, else the extension's type, never throws) and adds one: **`fileName` must equal the last path segment of `imageUrl`** (so the saved file can never be named differently from the picture actually fetched). `downloadImage` keeps its signature and behaviour and is built on it; its existing tests stay green unchanged.
2. **The decision logic, pure.** A new VM-testable function (in a new file, e.g. `lib/customer/download/image_save_logic.dart`), e.g.:

   ```text
   SaveOutcome saveCheckedImage(CheckedImage image, {
     required bool Function(CheckedImage) canShareFiles,
     required Future<void> Function(CheckedImage) shareFiles,
     required bool Function(CheckedImage) download,
   })   -> Future<SaveOutcome>, SaveOutcome = shared | cancelled | downloaded | failed
   ```

   - `canShareFiles` true: call `shareFiles` **synchronously, before any `await`** (the browser only allows a share during the tap; see 3). Completes: `shared`. Fails because the customer closed the menu (the browser's `AbortError`): `cancelled`, and **no download**. Fails any other way (e.g. `NotAllowedError`, `TypeError`): fall back to `download`.
   - `canShareFiles` false or throws: `download`.
   - `download` true: `downloaded`; false or throws: `failed`. Never throws.
   - The error kinds reach the pure logic as a small Dart value (e.g. a `ShareCancelled` exception thrown by the web layer), so the logic never sees a JS type.
3. **Prepare first, so the tap stays a tap.** Browsers only open the share menu while the tap is "fresh"; iOS Safari is strict, and a network fetch between the tap and `share` can make it refuse. So the module offers two calls:
   - `prepareImage(url, fileName)`: fetches and checks once (step 1) and keeps the result in memory (one picture, under 1 MiB by the server's own limit), keyed by **both** url and file name; a different url or name replaces it. Failures are not cached.
   - `saveImage(url, fileName) -> Future<SaveOutcome>`: uses the prepared picture if it matches both, without fetching again; otherwise fetches first (the share may then be refused, which falls back to the download, see 2) .
   The page calls `prepareImage` when the QR is shown (`qr-static-viewer-page`).
4. **The web layer** (`image_save_web.dart`, behind the same kind of conditional export as `image_download.dart`; a stub on the VM that says "can't share" and saves nothing):
   - builds one `web.File` from the checked bytes, with the checked file name and the checked type;
   - `canShareFiles`: `navigator.canShare` exists **and** returns true for `{files: [thatFile]}`; a missing function, a throw or a non-secure page means false;
   - `shareFiles`: `navigator.share({files: [thatFile]})` with **files only** (no `url`, no `text`, no title carrying any order data);
   - `download`: the existing Blob-and-link save, unchanged.
   - `canSaveImage` stays as today (true on web), so the button is shown on web exactly where it is today.
5. **Security rules (the QR is the shop's payee code, the trust anchor).**
   - Only a same-origin `/api/images/<picture-name>` address is ever fetched or shared, the one from `OrderApiClient.imageUrlForName`; anything else is refused before any fetch.
   - The fetch sends **no headers** of its own: never `X-Order-Key`, never a staff header. The fetch function takes only the url, so no caller can add one.
   - What is shared or downloaded is **the image file itself**: the same bytes as served, never decoded, resized, re-encoded or re-drawn; never a QR made by the app (no `qr_flutter` for it).
   - The type is one of png / jpeg / webp only (never e.g. `image/svg+xml` from a header).
   - Nothing about the order (id, key, items, amount, note) goes into the shared data or the file name.

## Non-goals

- Any widget or page change (`qr-static-viewer-page`).
- Writing into Photos / the Gallery directly (impossible from the web, see above), a native app, a new dependency, a service worker.
- The long-press-on-a-real-`<img>` option (QRV1 alternative; a separate card if the owner picks it).
- The suspended `payment_qr_page.dart`.

## Tests written with the change

Pure tests on the Dart VM (like `copy_text_logic_test.dart`), with fakes for `fetch`, `canShareFiles`, `shareFiles`, `download`:

- `fetchCheckedImage`: refuses a cross-origin, `//host`, `data:`, `javascript:` or non-image address and a file name that isn't the url's last segment, **without calling fetch**; trusted vs untrusted `Content-Type` as today; non-200 / empty / thrown fetch = null; bytes are returned unchanged (same list contents).
- `saveCheckedImage`: can share -> `shareFiles` gets the same bytes, name and type, `download` not called, `shared`; **`shareFiles` is called before the returned future is awaited** (call it, check the fake's flag, then await); cancelled -> `cancelled`, no download; other share error -> download with the same bytes, name and type -> `downloaded`; can't share -> download; `canShareFiles` throws -> download; download false or throws -> `failed`; never throws.
- `prepareImage` / `saveImage`: prepared then saved -> one fetch only; saved without prepare -> fetches; prepared for another url or name -> fetches again; a failed prepare is not cached.
- The fetch fake records what it was given: only the url, and the url equals the input.
- Existing `image_download_logic_test.dart`, `image_download_rules_test.dart`, `image_download_test.dart` stay green unchanged.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Logic as listed | new tests, `make test` exit 0 (gate) |
| Today's download behaviour unchanged | existing download tests green (gate) |
| `make analyze`, `make format-check`, `make boundaries` | exit 0 (gates) |
| The web file compiles for the web | `flutter build web -t lib/customer/main.dart` once, exit code recorded in the review (not a Makefile gate; the VM tests never compile `package:web`) |
| No new dependency; `pubspec.yaml` and `pubspec.lock` unchanged | `code-reviewer` (diff) |
| Security rules in Goal 5 (same origin only, no headers, file bytes only, no order data in the share) | `code-reviewer` (review) |
| The share menu opens on iPhone Safari and Android Chrome over HTTPS, and "save" puts the QR in Photos / the Gallery; plain `http://customer.local` falls back to the download | owner acceptance on real phones: **unverified** until done |

## Security review

Not set. This card adds no HTTP route, no JSON parsing, no CORS or proxy change, no dependency and no CI change (the Safety-policy triggers). It reuses the existing same-origin fetch of a public picture and hands the same bytes to a browser API. The reviewer must still check Goal 5 explicitly, and may ask for a `security-reviewer` pass if the diff turns out to touch anything beyond that.

## Environment limits

`flutter test` runs on the Dart VM and never runs `package:web`, so the real `navigator.share` path is untested by agents. Agents can't open a phone's share menu.

## Queue position

No blockers (only `lib/customer/download/` and its tests, which no queued card edits). Can run any time after the owner answers QRV1; must be archived before `qr-static-viewer-page`.

## Decided by the owner (2026-12-07)

The owner asked to run the QR cards (`qr-image-share-logic`, then `qr-static-viewer-page`) after being told the QRV decisions take the card defaults. So **QRV1 = the default: Web Share with files, then today's download as the fallback.** No native plugin, no new dependency. (QRV2 to QRV5 are on `qr-static-viewer-page` and take their defaults there.)
