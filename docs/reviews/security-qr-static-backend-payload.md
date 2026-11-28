---
task: qr-static-backend-payload
status: passed
p0: 0
p1: 0
---

# Security review: qr-static-backend-payload

Reviewer: security-reviewer (the card's `securityReview: required` was added because an environment value names a file that the backend stat-s). Read-only; nothing run. **P0 0, P1 0, P2 0.**

## Checked and clean

1. **Path traversal and file disclosure.** The name is validated before any path is built: trimmed, no control character, length 1 to 80, then the picture-name rule `^[a-z0-9][a-z0-9-]{0,63}\.(jpg|jpeg|png|webp)$` (no `/`, `\`, `..`, `%`, spaces or capitals; Dart's `$` is not multiline, so an embedded newline fails). The route validates after URL-decoding, so encoded names are covered. A symlink with a valid name is not served (`typeSync(followLinks: false)` must return a regular file): a 404 on the route, "disabled" for the setting. A symlinked `IMAGES_DIR` or parent folder is still followed, as before; only the owner controls it (the accepted trust root).
2. **The route refactor is not weaker.** The shared `isServableImageFile` keeps the same `followLinks: false` check, the same must-be-a-file check, the same 1 MiB cap and the same `FileSystemException` handling as the old inline code; the `readAsBytesSync` length re-check stays as the last guard and the TOCTOU window is the same as before.
3. **No output or crash.** The startup line prints only `enabled` or `disabled (missing or invalid: STATIC_QR_IMAGE)`, never the value, the folder path or an exception text (asserted by a test). Only `FileSystemException` can come from the stat calls and it is caught; a missing folder is "disabled"; an invalid name becomes null before any I/O.
4. **Cost.** One lstat and one length check per call, no read, no loop, name capped at 80 characters: safe to call on every public request later.
5. **No leak before wiring.** Nothing but the startup line reads the setting; `describe()` is unchanged.
6. **Dependencies and secrets.** None added; the new imports stay inside `backend/` (invariant 4).
7. **Tests.** They cover valid and invalid names (traversal, slash, capitals, control characters, over-length), unset, empty and trimmed values, a file created later, a missing folder, a folder with the file's name, a symlink, 1 MiB + 1 and exactly 1 MiB, and the startup line leaking nothing; each makes a temp folder deleted in `tearDown`. The existing images route tests (over 1 MiB, exactly 1 MiB, folder named like a picture) still pass after the refactor (`make backend-test` exit 0, 781 tests).

## Needs confirmation in a real environment

That the next card (`qr-static-backend-schema-and-create`), when it wires the setting into the public `GET /payment-info` and `POST /orders`, returns only fixed messages and never the file name or the folder path in an error.
