---
task: qr-static-docs
status: passed
p0: 0
p1: 0
---

# Review: qr-static-docs

## Candidate

The uncommitted working-tree diff of `CLAUDE.md`, `docs/deploy.md`, `docs/runbook-local.md` and `lib/shared/l10n/README.md`. It holds the work of the three docs cards `status-finished-docs`, `staff-login-docs` and `qr-static-docs`, which edit the same files; each reviewer judged only its own card's part. The owner approved `CLAUDE.md` edits for this run (2026-12-04). No code changed. The owner's own uncommitted edits in `docs/deploy.md` 11b (a real login name in place of `SSH_USER`) were left untouched.

Independent reviewer: `code-reviewer` (read-only). No security review: the cards don't require one and the diff crosses no "Safety policy" trigger (no endpoint, parser, proxy config, dependency, CI or permission change; docs only).

`CLAUDE.md` no longer has a "Layout" tree, so there was nothing to add `lib/customer/download/` to. The "Contract ahead of code" note was removed: every task it named has shipped, and it said to remove it with the last of them.

## Gates

| Command | Exit code | Note |
|---|---|---|
| `make check` | **2** | stopped at `analyze`; `format-check` (0 files changed) and `boundaries` (ok) passed before it |
| `make analyze` (inside `make check`) | **2** | 37 infos, all `deprecated_member_use`: `package:flutter/material.dart` deprecated in the local Flutter 3.50.1 (CI pins 3.47.7). The diff changes no Dart file |
| `make test` | 0 | 1013 passed |
| `make backend-analyze` | 0 | no issues |
| `make backend-test` | 0 | 1010 passed |

**`make check` is not green in this session.** The acceptance row "`make check` green" is **unmet** locally. The card is not archived until it is green (CI on 3.47.7, or a separate fix) or the owner accepts otherwise.

## Round 1: passed. P0 0, P1 0, P2 8

Checked against `shop_settings.dart` and `bin/server.dart` (startup lines), `images_api.dart` / `menu_image.dart` (1 MiB, 5-minute cache, name rule), both suspension constants, `static_qr_payment_page.dart`, `static_transfer_note.dart`, `orders_page.dart`, `database.dart` (steps 9-12), the systemd unit (`IMAGES_DIR`, `ReadOnlyPaths`, user), `compose.yaml` (`/data` mount, uid 10001), `backup.sh` and the backup image. No `ready` / `delivered` outside history; only the placeholder image name appears; the neutral-name note is present.

- **P2-1:** `CLAUDE.md` "Payment by bank transfer" intro still says the bank details switch "Chuyển khoản" on in the cart; it is `STATIC_QR_IMAGE` now. Runbook 4e step 6 doesn't say what the not-ready tile looks like.
- **P2-2:** `CLAUDE.md` "Trust" bullet still says the deploy docs "are to say" the backend has no write access; true for systemd only, not Docker (deploy.md 11a.11 says so honestly).
- **P2-3:** the "Try it in the demo" line likely can't work: the demo on `localhost:8082` has no `/api` proxy (`demo.dart` says it needs one). Unverified.
- **P2-4:** `deploy/docker/backend.env.example` has no `STATIC_QR_IMAGE` line and an out-of-date bank comment. Outside the card's `docs` scope: follow-up.
- **P2-5:** runbook 4a calls `bank transfer: enabled` "Good"; it is needed only for open old-style orders.
- **P2-6:** the picture-name rule in runbook 4e / 4a and deploy 5.5 / 11a.11 omits "starts with a letter or digit, at most 64 characters before the extension".
- **P2-7:** `CLAUDE.md` still says "a new page in `lib/customer/pages/`" and "a conditional export in `lib/customer/`" instead of the real file names.
- **P2-8:** `make check` not green (see Gates).

## Owner observations (not this card's defects)

- `docs/deploy.md` 11b (owner edit): `install -m 600 -o SSH_USER -g quan38 …` mixes the placeholder and the real name and would fail; probably `-o quan38`.
- The same block puts a real login name into a tracked doc. Decide before committing.

## Unverified (owner acceptance)

Every server command; scanning the QR and the downloaded file with a banking app; "Tải mã QR" on iOS Safari; the demo line.

## Re-review 1: passed. P0 0, P1 0, P2 1 (optional)

Fixed and confirmed against the code: P2-1 (CLAUDE.md intro ties the off state to `STATIC_QR_IMAGE`; runbook 4e step 6 names the greyed tile), P2-2 (CLAUDE.md "Trust": systemd read-only, Docker host permissions only), P2-3 (runbook 4e: try it with the two apps; the demo has no `/api` proxy on 8082), P2-5 (runbook 4a "Check"), P2-6 (full name rule in runbook 4e / 4a and deploy.md 5.5 / 11a.11), P2-7 (CLAUDE.md names the real files).

New optional P2: runbook section 1 still offers the split-screen demo on 8082 without the "no `/api` proxy" caveat (pre-existing).

Gates after the fixes (this session): `make check` **2** (`format-check` 0 files changed, `boundaries` ok, `analyze` the same 37 `material.dart` deprecation infos from Flutter 3.50.1, 0 other issues); `make test` 0 (1013); `make backend-analyze` 0; `make backend-test` 0 (1010).

**Deferred follow-ups:**
- P2-4: `deploy/docker/backend.env.example` needs a `#STATIC_QR_IMAGE=qr-thanh-toan.png` line and a corrected bank comment (outside `docs` scope).
- A read-only Docker mount for the images folder (`compose.yaml` change, untested).
- Runbook section 1 demo caveat (above); runbook 3a step 1 still has the short picture-name rule.
- P2-8: `make check` (environment).

**Not archived:** the acceptance row "`make check` green" is unmet locally (environment: local Flutter 3.50.1 vs CI 3.47.7; no Dart file changed). The card stays in `docs/tasks/` until `make check` is green (CI, or a separate fix) or the owner accepts archiving on the other gates.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
