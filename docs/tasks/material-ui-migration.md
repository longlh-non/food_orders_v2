---
executor: task-executor
scopes: [customer, restaurant, shared]
workKinds: [flutter, quality-gate]
blockedBy: [gates-green-material-deprecation]
securityReview: required
---

# Move from `package:flutter/material.dart` to `package:material_ui` and remove the 37 ignores

**Blocked on the owner.** This adds a new dependency, `material_ui`, so the owner must approve it first (invariant 5). Without that approval, stop and ask. The security review is required because it changes dependencies.

## Why

Flutter has deprecated `package:flutter/material.dart` since v3.47.0-0.0.pre, in favour of the pub package `material_ui`. `gates-green-material-deprecation` silenced the 37 resulting infos with line ignores, to get `make check` green. This card does the real migration.

## Goal

1. Check that a `material_ui` version exists that works on CI's pinned Flutter (3.47.7) and on the owner's local Flutter (3.50.1 as of 2026-12-04). If none does, stop and report.
2. After the owner's approval, add it with `flutter pub add`. Never hand-edit `pubspec.lock`.
3. Replace the 37 imports and remove the 37 `// ignore: deprecated_member_use (material_ui migration ...)` lines.
4. `make check` must exit 0 on both Flutter versions. Use a scratchpad copy for the pinned version, run with `make bootstrap` first, as CI does.

## Non-goals

- Changing CI's Flutter pin.
- Any UI change.

## Acceptance

| Criterion | Verified by |
|---|---|
| `grep -rn "deprecated_member_use (material_ui" lib test` prints nothing | command |
| `make check` exits 0 on 3.50.1 and on 3.47.7 | gates |
| The apps look the same | owner acceptance in a browser (unverified until then) |
