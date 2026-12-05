---
task: gates-green-material-deprecation
status: passed
p0: 0
p1: 0
---

# Review: gates-green-material-deprecation (code-reviewer)

## Changed paths

- 37 files under `lib/` and `test/`: one line ignore each, placed directly above `import 'package:flutter/material.dart';`.
- `test/staff_login_test.dart`: `debugPrint` is now restored in a `try`/`finally` inside the test body.

## Gates

All logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Flutter | Exit | Log |
|---|---|---|---|
| `make check` (before the change) | 3.50.1 | 2 (37 infos) | `db3-final-check.log` |
| `make check` (before the change, scratchpad copy) | 3.47.7 | 2 (the same 37 infos) | `pin-check2.log` |
| `make check` | 3.50.1 (local) | **0** | `green-check-350.log` |
| `make check` (rsync copy) | 3.47.7 | **0** | `green-check-3477.log` |
| `make bootstrap`, then `make check` (copy of the tracked and untracked files, without `sample/`, in CI's order; the version and exit code are in the log) | 3.47.7 | bootstrap 0, check **0** | `green-check-3477-ci.log` |

## Findings: P0 0, P1 0, P2 3

- **P2-1: the logs had no version and no exit code.** Fixed: `green-check-3477-ci.log` records `flutter --version`, `bootstrap exit=0` and `make check exit=0`. The local run's exit 0 was recorded by the command that ran it in this session.
- **P2-2: the scratchpad copy is not identical to CI.**
  - The bootstrap order is now covered by `green-check-3477-ci.log`. The regenerated translation files pass `format-check` on 3.47.7.
  - The copy still contains the uncommitted `menu-db3-backend-pricing` work. Commit both together, or CI will run on a different tree.
  - The real CI run stays **unverified** until the owner pushes.
- **P2-3: the follow-up existed only inside this card.** Fixed: new active card `docs/tasks/material-ui-migration.md`, which needs the owner's approval for the new dependency.

## Archived (2026-12-04)

`make check` now exits 0 on the final tree: local Flutter 3.50.1 (`scratchpad/green-check-350.log`) and CI's pinned 3.47.7 (`scratchpad/green-check-3477-ci.log`), after `gates-green-material-deprecation`. The card moved to `docs/tasks/done/`.
