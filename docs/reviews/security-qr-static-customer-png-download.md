---
task: qr-static-customer-png-download
status: passed
p0: 0
p1: 0
---

# Security review: qr-static-customer-png-download

Reviewer: security-reviewer (the card has `securityReview: required`: "it fetches a file and builds a Blob and a download link in the browser"). Read-only; gates were run by the main session (see `execute-qr-static-customer-png-download.md`). **P0 0, P1 0.** Two P2s, both fixed in this round.

## Checked and clean

1. **Same-origin enforcement is the core property here, and it holds.** `isSameOriginImagePath`'s regex (`^/api/images/[a-z0-9][a-z0-9-]{0,63}\.(jpg|jpeg|png|webp)$`) can never match a value with a scheme (`https://`, `javascript:`, `data:` all fail at the literal `/api/images/` prefix), a protocol-relative `//host/...` form, or a path-traversal segment (no `/` or `.` in the allowed character class before the extension, and the match is fully anchored). `downloadImage` calls this check itself, first, before any network access — it does not merely document the contract and trust a caller.
2. **No SVG-or-similar script-execution path.** The URL regex only ever allows four extensions (`jpg`/`jpeg`/`png`/`webp`); `.svg` can never reach a fetch at all. The downloaded file is always offered via `<a download>` (forces Save-As, never inline render), so even a hypothetical mismatched `Content-Type` couldn't cause in-browser execution.
3. **No new dependency; `http` and `package:web` are both pre-existing.** The `_save` implementation is functionally identical to the already-shipped `lib/restaurant/download/save_file_web.dart`.
4. **Resource cleanup.** `save`/`_save` is only ever called after every gate (same-origin URL, valid `fileName`, successful fetch, resolved image type) has already passed, so a refused download never creates a `Blob` or object URL. The object URL is revoked after a 10-second delayed `Timer`, matching the existing accepted pattern elsewhere in the app.

## P2 (found and fixed) — the content-type allowlist was wider than necessary

`_resolveMime` trusted any server `Content-Type` that merely started with `image/`, not just the three types the backend's `GET /images/{file}` contract actually serves (`image/jpeg`, `image/png`, `image/webp`). Not exploitable today — the URL is same-origin-restricted so an external attacker can't inject the header, and the backend never serves anything else — but a looser allowlist than structurally necessary, and it would have silently widened if the backend ever started serving e.g. `image/svg+xml` (SVG can embed a script) for a misnamed file. **Fixed:** the check now requires exact membership in `{'image/png', 'image/jpeg', 'image/webp'}`.

## P2 (found and fixed) — `fileName` itself was never validated

Only `imageUrl` was checked against the same-origin/picture-name rule; a future caller could pass a `fileName` not derived from that rule. Not an injection vector today (`.download` is a DOM property assignment, not string-concatenated), but since this module is explicitly meant to be reused by a later card, re-validating `fileName` the same way closes it for any future caller, intentional or buggy. **Fixed:** `downloadImage` now also requires `mimeForFileName(fileName) != null` before doing anything, refusing before any fetch.

## Deferred

None — both P2s were fixed in this round.

## Needs real-environment confirmation

Unchanged from the execute report: the file actually downloading in Chrome/iOS Safari and the saved image scanning correctly — owner acceptance, unrelated to this diff's security properties.
