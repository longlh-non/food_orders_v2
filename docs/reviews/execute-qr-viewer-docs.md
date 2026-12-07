---
task: qr-viewer-docs
status: passed
p0: 0
p1: 0
---

# Review: qr-viewer-docs (code-reviewer)

Docs only; no security review set. The owner approved the `CLAUDE.md` edit for this card on 2026-12-07 ("approve the edit CLAUDE.md"), covering Goals 1 and 2 only; recorded on the card and in `docs/decisions.md`.

## Changed paths

- `CLAUDE.md`, the no-amount transfer bullets only, plus one rewritten Known-limitations bullet:
  - **QR image bullet:** the picture is tappable once drawn, with the line "Chạm vào mã QR để phóng to"; it opens a full-screen `fullscreenDialog` view of the same file (`qr_image_viewer_page.dart`) with pinch-zoom 1x to 4x, a "Đóng" button and the same save button; the viewer builds no address of its own and shows no order id, key, item or amount.
  - **"Tải mã QR" bullet:** "shown on web only" is now "offered on web only", pointing at the Save bullet.
  - **"Download" bullet, now "Save"** (download decided 2026-11-26; share menu first, requested by the owner 2026-12-05): the file is fetched only from a same-origin `/api/images/<picture-name>` path, png/jpeg/webp only, bytes exactly as served and checked once when the picture is drawn (if that did not finish, the tap fetches and checks it first and the share menu may then be refused); the share menu is tried first (Web Share with files through `package:web`, only in a secure context, files only, nothing about the order); the fallback is the Blob download with the downloads message; closing the menu downloads nothing and shows no message; no new dependency; web-only conditional exports; the plain-words sentence that a web page can't write into Photos or the Gallery by itself (a direct save would need a native app, QRV5, not planned); how iOS Safari and Android Chrome treat it stays "owner acceptance (unverified)".
  - **Known limitations:** the old "unverified on iOS Safari" bullet became one bullet: saving is unverified on every real phone; on plain `http://` there is no share menu, only the download; whether "save" lands in Photos or the Gallery is unverified; the viewer's iOS behaviour (a full-screen dialog has no swipe-back) and the browser back button are unverified.
- `docs/runbook-local.md`, section 4e: a "Phone checklist for the QR picture" (7 steps for iPhone Safari and Android Chrome on the HTTPS site, and the download check on `http://customer.local`; nothing deletes data; a "record date, phone, browser and result" line that says "not yet recorded"), the changed "Turn it on" step 7, and the "What the customer sees" paragraph.

## Gates

| Command | Exit | Log |
|---|---|---|
| `make check` (executor, docs only; it does not read docs) | 0 | `qrdocs-check.log` |
| `make check` (final, whole tree after the code cards were committed; app +1286, backend +1166) | 0 | `qrdocs-final-check.log` |

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

## Findings: P0 0, P1 0, P2 5 (all fixed)

- `CLAUDE.md` said "only on a secure page, HTTPS"; the code checks `isSecureContext`. Now "in a secure context (HTTPS)".
- "checked once, ahead of the tap" was imprecise: the check runs once when the picture is drawn; if it did not finish, the tap fetches and checks it first. Now said.
- The "share menu first, 2026-12-05" label did not say it was the owner's request. Now "requested by the owner 2026-12-05".
- Runbook step 3 told the owner not to try a swipe, so its absence on iPhone would never be observed. Now: try an edge swipe too and write down what happens (it is not expected to close the view).
- The runbook "What the customer sees" paragraph was stale next to the new checklist. Now mentions the tap-to-enlarge line and the share hint.

Confirmed by the reviewer against the code: every statement about the tap, the viewer, the save path, the same-origin and type checks, the cancel behaviour and the web-only offer is true; nothing is claimed verified that no agent could verify; the edit stays inside the approved bullets; the runbook quotes match `app_vi.arb`.

## Decisions made during the work

- **The existing "unverified on iOS Safari" Known-limitations bullet was rewritten, not a second bullet added,** to respect "one bullet".
- **"Download" was renamed "Save"** and keeps its 2026-11-26 decision date beside the 2026-12-05 share-first change, so the history stays visible.
- **The hint text and the downloads message are described in prose,** not quoted in full, to keep `CLAUDE.md` short.
- **The review's deferred notes** (no CSP or keyboard focus on the tap, `AbortError` possibly not always meaning "dismissed") are not added to `CLAUDE.md`, because the approval limited the bullet to the viewer's iOS swipe-back and browser back.

## Unverified

- The share menu, where "save" lands in Photos or the Gallery, iOS swipe-back and browser back, and whether a bank app reads the saved picture: all on real phones; marked unverified in `CLAUDE.md` and in the checklist.
- Not changed, for the owner to decide: the "Languages" wording-status paragraph of `CLAUDE.md` lists later vi drafts but does not name the new QR and checkout texts; editing it is outside this approval.
