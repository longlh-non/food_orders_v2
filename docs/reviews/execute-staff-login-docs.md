---
task: staff-login-docs
status: passed
p0: 0
p1: 0
---

# Review: staff-login-docs

## Candidate

The uncommitted working-tree diff of `CLAUDE.md`, `docs/deploy.md`, `docs/runbook-local.md` and `lib/shared/l10n/README.md`. It holds the work of the three docs cards `status-finished-docs`, `staff-login-docs` and `qr-static-docs`, which edit the same files; each reviewer judged only its own card's part. The owner approved `CLAUDE.md` edits for this run (2026-12-04). No code changed. The owner's own uncommitted edits in `docs/deploy.md` 11b (a real login name in place of `SSH_USER`) were left untouched.

Independent reviewer: `code-reviewer` (read-only). No security review: the cards don't require one and the diff crosses no "Safety policy" trigger (no endpoint, parser, proxy config, dependency, CI or permission change; docs only).

`CLAUDE.md` no longer has a "Layout" tree or a "How the Flutter side consumes it" section (removed in an earlier commit), so the staff-login file list went into the "Code:" bullet of "Staff ID and password". The card's "restarting the backend does not sign anyone out (if confirmed)" was **not** followed: the shipped `StaffSessions` deletes every session at each start, and the docs say so.

## Gates

| Command | Exit code | Note |
|---|---|---|
| `make check` | **2** | stopped at `analyze`; `format-check` (0 files changed) and `boundaries` (ok) passed before it |
| `make analyze` (inside `make check`) | **2** | 37 infos, all `deprecated_member_use`: `package:flutter/material.dart` deprecated in the local Flutter 3.50.1 (CI pins 3.47.7). The diff changes no Dart file |
| `make test` | 0 | 1013 passed |
| `make backend-analyze` | 0 | no issues |
| `make backend-test` | 0 | 1010 passed |

**`make check` is not green in this session.** The acceptance row "`make check` green" is **unmet** locally. The card is not archived until it is green (CI on 3.47.7, or a separate fix) or the owner accepts otherwise.

## Round 1: passed. P0 0, P1 0, P2 5

Checked against `staff_sessions.dart`, `staff_api.dart`, `staff_session_controller.dart`, `staff_session_storage_web.dart`, `staff_login_page.dart`, `staff_action.dart`, `export_month_dialog.dart`, `staff_login_gate.dart`, `demo.dart`, `app_vi.arb` and both deploy Caddyfiles: 16 h, the 20-session cap, logout 204/401/403, the storage key, the export always asking for the password, the lock and the session, the screen texts. The curl recipe keeps the password and the token out of history, `ps` and the project; the `sed` pattern matches the compact reply.

- **P2-1:** `docs/runbook-local.md` 4d lists "someone signed out on this device" as a cause of "Phiên đăng nhập đã hết…"; a sign-out shows the plain login screen.
- **P2-2:** section 4 step 5 now mentions the login screen, but its 403 line is the export's text only.
- **P2-3:** "The old headers still work everywhere": not on `POST /staff/logout`.
- **P2-4:** `make check` not green (see Gates).
- **P2-5:** same as status-finished-docs P2-2 (deploy checklist row 9 order).

Outside the card's files: `.claude/skills/local-ops/SKILL.md` still says the restaurant add form "does not exist yet" (follow-up).

## Owner observations (not this card's defects)

- `docs/deploy.md` 11b (owner edit): `install -m 600 -o SSH_USER -g quan38 …` mixes the placeholder and the real name and would fail; probably `-o quan38`.
- The same block puts a real login name into a tracked doc. Decide before committing.

## Unverified (owner acceptance)

Signing in, staying signed in after a reload, the 16 h expiry, several devices at once; the curl session commands against the live proxy (`curl -H @file` needs curl 7.55+).

## Re-review 1: passed. P0 0, P1 0, P2 1

P2-1, P2-2 and P2-3 were fixed (runbook 4d causes, section 4 step 5 403 line, "old headers" on logout) and confirmed. New P2: the 4d fix listed "the device clock says the 16 hours were over when the page was opened" under "the next staff tap shows …", but in that case the login screen shows at once (`StaffSessionController.init`).

**After re-review 1 (not independently re-reviewed):** the executor moved that cause into its own sentence: "If the page is opened after the 16 hours (by this device's clock), that screen shows at once." One-sentence wording change in `docs/runbook-local.md` 4d, docs only.

Gates after the fixes (this session): `make check` **2** (`format-check` 0 files changed, `boundaries` ok, `analyze` the same 37 `material.dart` deprecation infos from Flutter 3.50.1, 0 other issues); `make test` 0 (1013); `make backend-analyze` 0; `make backend-test` 0 (1010).

**Deferred:** P2-4 (`make check`, environment); follow-up: `.claude/skills/local-ops/SKILL.md` says the restaurant add form "does not exist yet" (needs per-task approval to edit `.claude/`).

**Not archived:** the acceptance row "`make check` green" is unmet locally (environment: local Flutter 3.50.1 vs CI 3.47.7; no Dart file changed). The card stays in `docs/tasks/` until `make check` is green (CI, or a separate fix) or the owner accepts archiving on the other gates.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
