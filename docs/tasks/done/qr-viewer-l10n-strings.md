---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: [checkout-l10n-strings]
---

# l10n: texts for the enlarged QR view and for saving the QR to the phone

Planned 2026-12-05 from the owner's request (verbatim): "Let user tap on the QR image to make it easy to see and let them download it directly to iOS or Android images library". Strings only: no widget uses them yet. The UI card that uses them is `qr-static-viewer-page`.

**Do not start until the owner has answered QRV3 (wording) and QRV2 (pinch-zoom), or has said "use the defaults".** Write the answers in a "Decided by the owner" section at the end of this card before you start. If the owner picks the long-press option in QRV1, add the long-press hint key from the table below; otherwise skip it.

## Sources

- `lib/shared/l10n/app_vi.arb` (template, `@key` metadata and placeholders), the other 9 `app_*.arb` files, `lib/shared/l10n/README.md`, `test/shared/arb_completeness_test.dart`.
- CLAUDE.md "Languages": edit all 10 files, commit the regenerated `app_localizations*.dart` with them.
- Existing keys this card **reuses, not duplicates**: `paymentStaticDownload` ("Tải mã QR", the save button keeps this label by default, QRV3), `paymentStaticDownloadFailed`, `paymentStaticQrSemantics` ("Mã QR chuyển khoản của quán", reused as the viewer's title and the picture's label), `commonRetry`, `commonDownload`.
- Why this card is blocked by `checkout-l10n-strings`: all three queued l10n cards add keys to the same 10 ARB files and the same generated files; one after the other avoids merge conflicts. **If the owner wants this feature before the checkout answers (PAYUI1/2/9/10) are in,** swap the order: set this card's `blockedBy` to `[public-site-l10n-strings]` and add `qr-viewer-l10n-strings` to `checkout-l10n-strings`'s `blockedBy`. Say so in the review.

## Goal

Add these keys to **all 10** ARB files. Names may be adjusted to the existing naming; if you rename one, say so in the review.

| Key | vi draft | en draft | Used by |
|---|---|---|---|
| `paymentStaticQrTapToEnlarge` | Chạm vào mã QR để phóng to | Tap the QR code to enlarge it | a short line under the QR on the payment page; also the tap target's semantics hint |
| `paymentStaticQrZoomHint` | Dùng hai ngón tay để phóng to hoặc thu nhỏ | Use two fingers to zoom in or out | a line at the bottom of the enlarged view (only if QRV2 keeps pinch-zoom; skip otherwise) |
| `commonClose` | Đóng | Close | the visible close button of the enlarged view (first check that no key already says "Đóng"/"Close"; reuse it if one does) |
| `paymentStaticSaveShareHint` | Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào thư viện ảnh. | In your phone's share menu, choose to save the image to put the QR code in your photos. | a line under the save button, shown only where the browser can share files |
| `paymentStaticSavedToDownloads` | Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó và lưu vào thư viện ảnh. | The QR code was saved to your browser's downloads. You can open it there and save it to your photos. | a snackbar after the fallback download succeeded |
| `paymentStaticLongPressHint` (**only if QRV1 = long-press**) | Nhấn giữ ảnh để lưu vào thư viện ảnh | Press and hold the image to save it to your photos | the enlarged view, under the picture |

- `@key` metadata in `app_vi.arb`: a short `description` for each, saying where it appears and that the share-menu wording on the phone is the phone's own (iOS says "Save Image" / "Lưu hình ảnh" in the phone's language), so translators **must not** quote a menu label as if it were exact.
- **Do not change** `paymentStaticDownload` ("Tải mã QR"): CLAUDE.md names that button by this text (owner-confirmed layout, 2026-11-26). If the owner picks a new label in QRV3 (e.g. "Lưu mã QR"), change only its value in all 10 files here, and `qr-viewer-docs` updates CLAUDE.md.
- The other 8 languages (`de`, `es`, `fr`, `ru`, `lo`, `ja`, `zh`, `ko`) are machine drafts, unverified, as LANG5. No plural placeholders, so no Lao/Russian plural forms.
- `flutter gen-l10n` runs on `flutter pub get` / `make test`; commit the regenerated files.

## Non-goals

Using the strings (the UI card); any other text change; backend texts (LANG6).

## Tests written with the change

`test/shared/arb_completeness_test.dart` passes with the new keys in all 10 files. No new test; the UI card tests the texts on screen.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| All 10 ARB files have the new keys; generated files committed | `make test` exit 0 (completeness test, gate) |
| `paymentStaticDownload` unchanged unless QRV3 changed it | `code-reviewer` (ARB diff) |
| Gates | `make analyze`, `make format-check` exit 0 |
| vi wording | owner acceptance: **pending** |
| The other 9 languages | **unverified** machine drafts |

## Environment limits

Agents can't judge the wording in 8 languages, and can't see the phone's own share-menu wording.

## Queue position

After `checkout-l10n-strings` (same files; see the swap note above). Before `qr-static-viewer-page`.

## Decided by the owner (2026-12-07)

The owner asked to run the QR cards and took the card defaults (recorded in `docs/decisions.md`; the full text of QRV1 to QRV5 is on `qr-static-viewer-page`). For this card:
- **QRV1 = Web Share with files, then the download** (so `paymentStaticLongPressHint` is **skipped**).
- **QRV2 = a full-screen page with pinch-zoom** (so `paymentStaticQrZoomHint` is **added**).
- **QRV3 = the default wording:** the button keeps "Tải mã QR" (`paymentStaticDownload`, unchanged); "Chạm vào mã QR để phóng to"; the share hint, the after-download text and "Đóng" as in the table above; the zoom hint "Dùng hai ngón tay để phóng to hoặc thu nhỏ".
- `blockedBy` (`checkout-l10n-strings`) is done and committed (`67c2b05`); the ARB files are free.
