---
task: qr-viewer-l10n-strings
status: passed
p0: 0
p1: 0
---

# Review: qr-viewer-l10n-strings (code-reviewer)

No security review: strings only. Owner go-ahead with the QRV defaults on 2026-12-07 (recorded on the card and in `docs/decisions.md`).

## Changed paths

- `lib/shared/l10n/app_*.arb` (all 10): five new keys appended before the closing brace; `@key` descriptions in `app_vi.arb` only.
- The 11 regenerated `app_localizations*.dart` files (additions only against HEAD).
- `lib/shared/l10n/README.md`: a new section "Enlarged QR view and saving the QR to the phone".
- `docs/runbook-local.md`: one row in the Language review log, under the Checkout row.

| Key | vi text |
|---|---|
| `paymentStaticQrTapToEnlarge` | Chạm vào mã QR để phóng to |
| `paymentStaticQrZoomHint` | Dùng hai ngón tay để phóng to hoặc thu nhỏ |
| `commonClose` | Đóng |
| `paymentStaticSaveShareHint` | Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào thư viện ảnh. |
| `paymentStaticSavedToDownloads` | Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó và lưu vào thư viện ảnh. |

`paymentStaticLongPressHint` is skipped (QRV1 = share menu). `paymentStaticDownload` ("Tải mã QR") and every other existing text are unchanged. No widget uses the keys yet.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`. The working tree held another card's unfinished files while this one was finished, so the final check ran on a clean copy of HEAD with only this card's files applied.

| Command | Exit | Log |
|---|---|---|
| `flutter gen-l10n` (generated files additions only) | 0 | by hand |
| `make analyze`, `make test`, `make format-check`, `make boundaries`, `make check` | 0 | `qr2-*.log` |
| `make check` (final, clean copy of HEAD plus this card's files, after the Russian wording fix; app +1231, backend +1166) | 0 | `qr2-final-check.log` |

## Findings: P0 0, P1 0, P2 2 (both fixed)

- **P2-1 (fixed):** `app_ru.arb` `paymentStaticSaveShareHint` wrote the menu name in guillemets (`«Поделиться»`), reading like an exact phone menu label, which the descriptions tell translators not to do. Now "В меню отправки на телефоне ...", like the other nine languages. Regenerated; additions only.
- **P2-2 (resolved by P2-1):** the README sentence "the texts never quote a menu label" was slightly untrue until then.

Confirmed by the reviewer: all five keys in all ten files; the vi texts match the card exactly; de and es use the formal register; `fr` uses the typographic apostrophe; no existing key for "Close" or "Đóng" (`commonCancel` means cancel), so `commonClose` was right to add.

## Decisions made during the work

- **`commonClose` is new:** a search of `app_vi.arb` and `app_en.arb` found no existing "Đóng" or "Close".
- **The pinch-zoom hint is added** (QRV2 keeps pinch-zoom); the long-press hint is skipped (QRV1 = share menu).
- **A `description` for every key,** with the phone-wording warning on the two phone-related ones.
- **The two longer hints in all nine drafts refer only to "the share menu" and "save the image",** never a literal button name.

## Unverified

- The wording of the nine machine-drafted languages, Lao especially.
- The Vietnamese wording in the app, which the owner still accepts.
