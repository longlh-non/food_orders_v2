---
task: qr-image-share-logic
status: passed
p0: 0
p1: 0
---

# Review: qr-image-share-logic (code-reviewer)

No security review set (no new route, parsing, CORS, proxy, dependency or CI change); the reviewer checked the card's Goal 5 security rules explicitly. Owner go-ahead with the card default QRV1 (Web Share with files, then today's download) on 2026-12-07, recorded on the card and in `docs/decisions.md`.

## Changed paths

- `lib/customer/download/image_download_logic.dart`: `fetchCheckedImage` (one checked fetch: same-origin `/api/images/<name>` only, the file name must equal the url's last segment, bytes exactly as served, trusted types png/jpeg/webp only, null on any failure, never throws, the fetch takes only the url so no header can be added); `downloadImage` is built on it with the same signature and behaviour.
- `lib/customer/download/image_save_logic.dart` (new): `saveCheckedImage` (not `async`, so `shareFiles` runs synchronously inside the tap; cancelled means no download; any other share error, a false or throwing `canShareFiles` falls back to the download; a failed download is `failed`; never throws), `SaveOutcome`, `ShareCancelled`, and `ImageSaver` (`prepareImage` and `saveImage`, the cache keyed by url and name, a "latest request wins" guard and one shared pending fetch).
- `lib/customer/download/image_save_web.dart` (new): one `web.File` from the checked bytes, `canShare({files})` on a secure page, `navigator.share({files})` with files only, the `AbortError` detection by the thrown value's `name`; the stub saves nothing; `image_save.dart` is the conditional export. `image_download_web.dart`: the private `_save` is now public as `saveBytesAsDownload` (body unchanged).
- `test/customer/image_save_logic_test.dart` (new, 19 tests).

No page or widget change; `pubspec.yaml` and `pubspec.lock` unchanged. Nothing uses the new module yet: `qr-static-viewer-page` does.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make format-check`, `make boundaries`, the targeted tests (45) | 0 | `qr1-*.log` |
| fix round 1: `make analyze`, `make format-check`, `make boundaries`, the targeted tests (47), the web build proof | 0 | `qr1r1-*.log` |
| `flutter build web -t lib/customer/main.dart`, and a throwaway entry importing `image_save.dart` (deleted afterwards) | 0 | `qr1-webbuild*.log` |
| `make check` (final, whole tree; app +1231, backend +1166) | 0 | `co2-final-check.log` |
| `make check` on CI's pinned Flutter 3.47.7, on a copy of the tree | 0 (+1231, backend +1166) | `co-pin-check.log` |

## Findings

**Round 1: P0 0, P1 0, P2 3 (all fixed).**
- A slow earlier `prepareImage` could overwrite a newer one in the cache, losing the fresh tap. Fixed: a "latest request wins" counter.
- A tap while a prepare was still running started a second fetch, so the share ran after a network wait. Fixed: the pending fetch is reused when url and name match.
- `_isAbort` depended on a `DOMException` cast. Fixed: it reads the thrown value's `name` and treats only `AbortError` as a cancel; any failure of the check means "not an abort".
- A comment on `saveCheckedImage` now says the real web `shareFiles` is `async`, so a synchronous `ShareCancelled` is only possible in a test fake.

**Re-review 1: P0 0, P1 0, P2 1.** The reviewer traced the race cases by hand (slow A then fast B; save during a pending prepare; a different picture during a pending fetch; a failed fetch; a cache hit while an older fetch is pending) and the cached path has no `await` before the share. Both new tests would fail on the old code (read from the code; the executor's own mutation run was denied by the permission system, so neither was seen failing).
- **P2 (accepted, unverified):** `AbortError` isn't guaranteed to mean "the customer closed the menu". Chromium also throws it for "could not connect to Web Share interface", which would report `cancelled` and skip the download fallback. `canShare` is usually false there. Needs a real browser to confirm.

## Decisions made during the work

- **`ImageSaver` is a class** holding the cache and the injected browser calls, so it is testable on the VM; the web file holds one instance.
- **`downloadImage` now refuses a `fileName` that isn't the url's last segment** (the existing tests already pass matching names).
- **A throwing `shareFiles`** (synchronous or asynchronous) counts as "any other failure" and falls back to the download.
- **The latest-request counter is also bumped on a cache hit,** so a slow older fetch can't replace the cached picture.
- **Only the newest pending fetch is tracked,** not one per url; an older fetch still returns its image to whoever awaited it but doesn't write the cache.
- **`dart:js_interop_unsafe` `getProperty`** is used for the abort check (a public SDK library; plain `JSObject` has no `[]`).
- **The old `saveImageFile` is untouched,** so the current page keeps working until `qr-static-viewer-page`.

## Unverified

- The real share menu on iPhone Safari and Android Chrome over HTTPS, and that "save" puts the QR in Photos or the Gallery. Plain `http://customer.local` falls back to the download.
- The `AbortError` detection and the cancel behaviour in a real browser.
