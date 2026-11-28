---
task: qr-static-backend-payload
status: passed
p0: 0
p1: 0
---

# Review: qr-static-backend-payload

Changed (all under `backend/`): `lib/images_api.dart` (new shared `isServableImageFile`, used by the images route and by the new setting), `lib/shop_settings.dart` (field `staticQrImage`, `staticQrEnabled(Directory)`, `describeStaticQr(Directory)`), `bin/server.dart` (one startup line), and the new test `test/static_qr_setting_test.dart`. The card's `securityReview: required` was added before the reviews (an environment value names a file that is stat-ed). No routes, schema, payload code or Flutter code; nothing reads the setting yet (the next card wires it). No `CLAUDE.md`, no other card, not `docs/deploy.md` (the owner's separate uncommitted edit). The slug `qr-static-backend-payload` is historical: this card became the `STATIC_QR_IMAGE` setting when the owner changed the QR to an image.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make backend-analyze` | 0 | |
| `make backend-test` | 0 | 781 tests |
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | exactly 30 infos, the pre-existing baseline; no Flutter code changed |
| `make test` | 0 | 774 tests |
| `make check` | 2 | stops at `make analyze` on the baseline above; the later gates were run separately (rows above). Not claimed as passed. |

All gates were re-run by the main session after the executor finished; nothing changed afterwards.

## code-reviewer: P0 0, P1 0, P2 2 (deferred)

Every Goal bullet is met and no Non-goal was done. The picture-name rule (`isValidImageName`) and the file check (`isServableImageFile`) are shared, not copied, and the images route behaves as before: same `followLinks: false` type check, same 1 MiB cap, same `FileSystemException` handling (a 404), and the existing images route tests (folder, over 1 MiB, exactly 1 MiB, served files) stay green. Trimming, empty value, control characters inside, the 64-character-plus-extension limit and the non-multiline `$` are correct; the name is validated before it is joined to the folder, so the path cannot leave the images folder. `staticQrEnabled` reads the disk on every call and never throws. The startup lines match `CLAUDE.md` exactly and never print the value or the folder path; the folder variable is the one the images route uses. `describe()` and the `SHOP_*`/`BANK_*` behaviour are unchanged. The tests use temp folders and clean up.

## Security review: see `security-qr-static-backend-payload.md`.

## Deferred (written down)

- **P2:** `shop_settings.dart` now imports `images_api.dart` (and so shelf) for one helper. Acceptable inside `backend/`; the helper can move to `menu_image.dart` if more settings need it.
- **P2:** no test for a value with only a leading newline (`'\nqr.png'`); the trailing-newline case is covered. The symlink test would fail on Windows (this is a Linux project).
- The next card (`qr-static-backend-schema-and-create`) that wires the setting into `GET /payment-info` and `POST /orders` must return only fixed messages and never the file name or the folder path in an error.

## Unverified (owner acceptance)

The real server started with the owner's file prints `static QR transfer: enabled`; the image shows at `/api/images/<file>`; scanning the owner's QR with their own payment app (agents cannot scan).
