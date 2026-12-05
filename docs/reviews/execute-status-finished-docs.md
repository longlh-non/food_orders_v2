---
task: status-finished-docs
status: passed
p0: 0
p1: 0
---

# Review: status-finished-docs

## Candidate

The uncommitted working-tree diff of `CLAUDE.md`, `docs/deploy.md`, `docs/runbook-local.md` and `lib/shared/l10n/README.md`. It holds the work of the three docs cards `status-finished-docs`, `staff-login-docs` and `qr-static-docs`, which edit the same files; each reviewer judged only its own card's part. The owner approved `CLAUDE.md` edits for this run (2026-12-04). No code changed. The owner's own uncommitted edits in `docs/deploy.md` 11b (a real login name in place of `SSH_USER`) were left untouched.

Independent reviewer: `code-reviewer` (read-only). No security review: the cards don't require one and the diff crosses no "Safety policy" trigger (no endpoint, parser, proxy config, dependency, CI or permission change; docs only).

## Gates

| Command | Exit code | Note |
|---|---|---|
| `make check` | **2** | stopped at `analyze`; `format-check` (0 files changed) and `boundaries` (ok) passed before it |
| `make analyze` (inside `make check`) | **2** | 37 infos, all `deprecated_member_use`: `package:flutter/material.dart` deprecated in the local Flutter 3.50.1 (CI pins 3.47.7). The diff changes no Dart file |
| `make test` | 0 | 1013 passed |
| `make backend-analyze` | 0 | no issues |
| `make backend-test` | 0 | 1010 passed |

**`make check` is not green in this session.** The acceptance row "`make check` green" is **unmet** locally. The card is not archived until it is green (CI on 3.47.7, or a separate fix) or the owner accepts otherwise.

## Round 1: passed. P0 0, P1 0, P2 4

Checked against `app_vi.arb`, `order_status_dialogs.dart`, `orders_page.dart`, `orders_api.dart`, `database.dart` (step 9) and `mock_orders.dart`: the status labels, the button texts, which moves ask first, cash to `awaiting_payment` (allowed) and to `paid` (refused), cancelled is final, the report note, the `DELETE` and backup commands. `delivered` remains only in history sentences. No secret or personal detail in the agent text. The card's "nothing records who changed a status" is out of date (`order-status-audit-log` shipped); the text correctly says it is recorded since step 12.

- **P2-1:** `make check` not green (see Gates). Environment, not the diff.
- **P2-2:** `docs/deploy.md` 11b checklist row 9 asks for the new web builds on the Droplet before `up -d`, against the new "backend first, web after" order of 7.2 / 11a.6.
- **P2-3:** `docs/deploy.md` 7.2 takes the backup while the old backend still serves; orders placed between the backup and the stop would be lost on a rollback restore. Small at the shop's volume.
- **P2-4:** `CLAUDE.md` "Notifications" says "Đã nhận chuyển khoản" asks first; the code asks only on a `bank_transfer_static` order. The runbook is exact.

## Owner observations (not this card's defects)

- `docs/deploy.md` 11b (owner edit): `install -m 600 -o SSH_USER -g quan38 …` mixes the placeholder and the real name and would fail; probably `-o quan38`.
- The same block puts a real login name into a tracked doc. Decide before committing.

## Unverified (owner acceptance)

The backup, restart and reload order and re-downloading a report on the owner's machine; the dialogs in a browser.

## Re-review 1: passed. P0 0, P1 0

Fixed in one batch, all confirmed by `code-reviewer`: P2-2 (deploy.md 11b row 9: the new builds go up only after `up -d backend`), P2-3 (deploy.md 7.2: back up with no orders coming in, or stop the service first), P2-4 (CLAUDE.md "Notifications": "Đã nhận chuyển khoản" asks only on a `bank_transfer_static` order). The owner's 11b lines are byte-identical.

Gates after the fixes (this session): `make check` **2** (`format-check` 0 files changed, `boundaries` ok, `analyze` the same 37 `material.dart` deprecation infos from Flutter 3.50.1, 0 other issues); `make test` 0 (1013); `make backend-analyze` 0; `make backend-test` 0 (1010).

**Deferred:** P2-1 (`make check`, environment).

**Not archived:** the acceptance row "`make check` green" is unmet locally (environment: local Flutter 3.50.1 vs CI 3.47.7; no Dart file changed). The card stays in `docs/tasks/` until `make check` is green (CI, or a separate fix) or the owner accepts archiving on the other gates.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
