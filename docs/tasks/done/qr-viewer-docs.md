---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [qr-static-viewer-page]
---

# Docs: the enlarged QR view and saving the QR through the share menu

Planned 2026-12-05 from the owner's request (verbatim): "Let user tap on the QR image to make it easy to see and let them download it directly to iOS or Android images library". Brings the docs in line with what `qr-image-share-logic` and `qr-static-viewer-page` shipped.

**This card edits `CLAUDE.md`, which needs the owner's explicit approval for this task** (Safety policy). Without it, change only `docs/runbook-local.md` and list the proposed `CLAUDE.md` text in the review for the owner to apply.

## Sources

- CLAUDE.md "Payment by bank transfer" -> no-amount transfer: the bullet about the "Tải mã QR" button ("shown on web only, that saves the image file itself ... not a re-rendered QR") and the "Download" bullet ("`package:web` ... hands it to the browser as a Blob download ... How iOS Safari treats the download is owner acceptance"); "Known limitations".
- `docs/runbook-local.md` (the owner's acceptance steps; the static QR section).
- The two shipped cards and their reviews in `docs/tasks/done/` and `docs/reviews/`, including their "Decided by the owner" sections (QRV1 to QRV5).

## Goal

1. **CLAUDE.md** (with approval), in the no-amount transfer bullets:
   - The QR picture can be tapped to open a full-screen view (as decided in QRV2) of **the same file**, address from `OrderApiClient.imageUrlForName` only.
   - "Tải mã QR" (or the QRV3 label) first tries the phone's **share menu** with the file itself (Web Share with files, `package:web`, no new dependency; needs HTTPS and a browser that can share files), and falls back to the Blob download. The saved file is still the exact bytes served by `/api/images/<file>`, same-origin only, png / jpeg / webp only, never re-drawn; nothing about the order is shared.
   - One sentence in plain words: a web page can't write into Photos or the Gallery by itself; the customer picks "save" in the phone's menu. A direct save would need a native app (QRV5).
   - Keep "How iOS Safari treats it is owner acceptance (unverified)", now for the share menu too.
2. **Known limitations:** one bullet: on plain `http://` (local) there is no share menu, only the download; whether the share menu's "save" lands in Photos / Gallery on each phone is unverified.
3. **`docs/runbook-local.md`:** an owner acceptance checklist for real phones: iPhone Safari and an Android phone with Chrome, on the HTTPS site: tap the QR, pinch, close, back / swipe-back; tap "Tải mã QR", pick save, check Photos / Gallery, then open the bank app and read the QR from the saved picture; on `http://customer.local`, check the download and the downloads message. Add a line to record the date and the result.

## Non-goals

Any code change; the old QR-with-amount flow; the languages review log (unless the owner asks).

## Tests written with the change

None (docs only). The reviewer checks the text against the shipped code.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| CLAUDE.md describes the shipped behaviour exactly (or, without approval, the proposed text is in the review) | `code-reviewer` (review against the code) |
| The runbook has the phone checklist | `code-reviewer` (review) |
| Nothing claims the Photos / Gallery save was verified | `code-reviewer` (review) |
| `make check` still green | exit 0 (gate; docs-only, but required before archiving) |

## Environment limits

Agents can't run the checklist; it stays owner acceptance, "unverified", until the owner records a result.

## Queue position

Right after `qr-static-viewer-page`.

## Owner approval (2026-12-07)

The owner approved the `CLAUDE.md` edit for this task ("approve the edit CLAUDE.md", answering the request for `qr-viewer-docs`). The approval covers only the changes this card describes (Goal 1 and 2): the no-amount transfer bullets and one Known-limitations bullet. It does not carry over to any other task.
