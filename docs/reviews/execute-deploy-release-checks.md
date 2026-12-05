---
task: deploy-release-checks
status: passed
p0: 0
p1: 0
---

# Review: deploy-release-checks

## Candidate

- **`deploy/docker/backend.env.example`:** a commented `#STATIC_QR_IMAGE=qr-thanh-toan.png` (neutral fake name, points to 11a.11), and a corrected bank comment (the old transfer is suspended, `BANK_*` serve stored orders only).
- **`docs/deploy.md`:** section 8 items 9 to 13 (schema version 12, the static QR startup line, one "Chuyển khoản" order end to end, signed-in actions without a password and the export asking for it, sign-in again after a restart), and 11a.7 item 8 (the same with the Docker paths).

`docs/deploy.md` also holds the uncommitted, already-reviewed changes of `status-finished-docs`, `staff-login-docs` and `qr-static-docs`, and the owner's own 11b edits (untouched). No code changed.

Independent reviewer: `code-reviewer` (read-only). No security review: the diff crosses no "Safety policy" trigger. It only adds comment lines to an env example, plus owner checks; no endpoint, proxy config, exposure, dependency, CI or permission change.

## Gates

| Command | Exit code | Note |
|---|---|---|
| `make check` | **2** | `format-check` (0 changed) and `boundaries` (ok) passed; `analyze`: 37 infos, all `material.dart` deprecated in the local Flutter 3.50.1 (CI pins 3.47.7), 0 other issues |
| `make test` | 0 | 1013 passed |
| `make backend-analyze` | 0 | no issues |
| `make backend-test` | 0 | 1010 passed |

**`make check` is not green in this session:** the acceptance row is unmet locally (environment, not this diff).

## Round 1: passed. P0 0, P1 0, P2 3

Verified:
- the service user and DB path (`food-orders-backend.service`);
- the Docker bind, uid 10001 and `ORDERS_DB=/data/orders.db`;
- the final schema step 12;
- the startup line text (`shop_settings.dart:75`);
- sessions deleted at each start, and the "Phiên đăng nhập đã hết…" screen after the next tap;
- every UI label and flow;
- that a read-only `sqlite3` read of the live database is safe (rollback journal, `busy_timeout` 2000);
- that the env comments are valid for Compose `env_file`.

Nothing real or personal was added, and the 11b lines are byte-identical.

- **P2-1:** `journalctl -n 30` / `logs --tail 30` can miss the startup line later on (request logs, the Docker health check every 30 s).
- **P2-2:** the end-to-end test order, once "Đã phục vụ", counts as income in that month's Excel reports; the item also doesn't say "Đánh dấu đã phục vụ" asks first.
- **P2-3:** "a lower number means a step failed" is incomplete: a failed step stops the backend, so a lower number on a running service means the new backend isn't the one running.

Outside the card (owner): `docs/deploy.md` 11b `install -m 600 -o SSH_USER -g quan38 …` would fail; a real login name in a tracked doc.

## Unverified (owner acceptance)

Every check on the real server.

## Re-review 1: passed. P0 0, P1 0, P2 1

The three P2s were fixed and confirmed against the code:
- P2-1: the startup line is found with `journalctl -b … | grep -F` and `docker compose logs backend 2>&1 | grep -F`.
- P2-2: "Đánh dấu đã phục vụ" asks too, and the test order is cancelled afterwards ("Đổi trạng thái" → "Đã hủy"). The picker and the backend PATCH both allow `finished` → `cancelled`.
- P2-3: a lower `user_version` means the new backend isn't running, because a failed step rethrows and the process exits before listening.

New P2-A: in 11a.7, the version command's `cd /` leaves the shell in `/`, so the next relative `deploy/docker/compose.yaml` commands fail.

**After re-review 1 (not independently re-reviewed):**
- The executor put that command in a subshell: `(cd / && sudo -u '#10001' sqlite3 …)`.
- At the owner's choice (2026-12-04), the owner's own 11b line `install -m 600 -o SSH_USER -g quan38 …` was corrected to `-o quan38`.
- Both are one-line changes to `docs/deploy.md`; docs only.

Gates after the fixes: `make format-check` 0, `make boundaries` 0. No code changed since `make check` 2 (environment only), `make test` 0, `make backend-analyze` 0 and `make backend-test` 0.

**Not archived:** "`make check` green" is unmet locally (Flutter 3.50.1 deprecation infos; CI pins 3.47.7). The card stays in `docs/tasks/` until CI is green or the owner accepts otherwise.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
