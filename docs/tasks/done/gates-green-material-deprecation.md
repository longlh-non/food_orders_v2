---
executor: task-executor
scopes: [customer, restaurant, shared, dev-infra]
workKinds: [quality-gate, flutter]
blockedBy: []
---

# Make `make check` green again: the `material.dart` deprecation and the CI-only test failure

Owner request (2026-12-04): "Fix the 37 notices first". Four finished cards are waiting for `make check` before they can be archived: `menu-db3-backend-pricing`, `customer-copy-note-http-fallback`, and the earlier docs cards.

## Why

`make analyze` runs `flutter analyze --fatal-infos`. It fails on 37 `deprecated_member_use` infos:

> 'package:flutter/material.dart' is deprecated and shouldn't be used. Use package:material_ui/material_ui.dart instead. This feature was deprecated after v3.47.0-0.0.pre.

That is one info per file that imports `package:flutter/material.dart`, under `lib/` and `test/`. **CI's pinned Flutter 3.47.7 shows the same 37.** This was checked on 2026-12-04 with a 3.47.7 SDK on a copy of the tree; log at `scratchpad/pin-check2.log`. So CI is red on `analyze` as well, not only locally on 3.50.1.

`material_ui` is a pub package, not part of either SDK (checked: neither `packages/` folder has it). Moving to it would be:
- a **new dependency**, which needs the owner's approval (invariant 5);
- a change to 37 files;
- with unknown support on 3.47.7.

That is out of scope here, and recorded as a follow-up.

The second failure: on 3.47.7, `test/staff_login_test.dart` ("the gate signing in shows the orders page; the fields are cleared") fails with "The value of a foundation debug variable was changed by the test". The test overrides `debugPrint` and restores it only in `addTearDown`, which runs after 3.47.7's invariant check. It passes on 3.50.1.

## Goal

1. Every `import 'package:flutter/material.dart';` that triggers the info gets a line ignore right above it:
   ```dart
   // ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
   ```
   The analyzer accepts text after the rule name. Use one short, identical reason everywhere.
   - No `ignore_for_file`, so other deprecations in those files are still reported.
   - No change to `analysis_options.yaml`.
2. `staff_login_test.dart`: restore `debugPrint` inside the test body (`try` / `finally`) before the test returns. Keep the `addTearDown` as a backstop.
3. Nothing else changes: no behaviour, no dependency, no `pubspec.lock`, no `Makefile`, no `.github/`.

## Non-goals

- The `material_ui` migration.
- Upgrading CI's Flutter pin.
- Any other lint change.

## Tests and gates

No new tests; behaviour is unchanged. Gates:
- local Flutter 3.50.1: `make check` exits 0 (this means all of format-check, analyze, test, backend-analyze, backend-test and boundaries);
- CI's Flutter 3.47.7: `make check` exits 0 on a copy of the tree in the scratchpad.

## Acceptance criteria → verification

| Criterion | Verified by |
|---|---|
| `make check` exits 0 on 3.50.1 | gate, log |
| `make check` exits 0 on 3.47.7 (CI pin) | gate on a scratchpad copy, log; the real CI run is the owner's after the push (unverified until then) |
| Only import-line ignores plus the one test fix; no other lint hidden | `code-reviewer` |

## Follow-up (not this card)

Migrate to `package:material_ui` once the owner approves the new dependency and it is known to work on the CI pin. Then remove the 37 ignores.
