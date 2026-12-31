---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: []
---

# L10n: strings for the two-column orders screen

Strings first, in their own card (same pattern as `qr-static-l10n-strings`), so the layout card has no wording to invent. Follow `CLAUDE.md` "Languages": edit **all 10** `lib/shared/l10n/app_*.arb`, `app_vi.arb` is the template with the `@key` metadata, regenerate and commit `app_localizations*.dart`, update `lib/shared/l10n/README.md` and the wording-status note (the `vi` text is an agent draft awaiting owner acceptance; the other 9 are machine drafts, unverified).

## New keys (draft `vi` wording, owner to accept, D10)

| Key | vi draft | Used for |
|---|---|---|
| `ordersColumnHandled` | "Đơn đang xử lý" | left column header / first tab |
| `ordersColumnWaiting` | "Chờ xác nhận thanh toán" | right column header / second tab |
| `ordersHandledEmpty` | "Chưa có đơn nào đang xử lý." | left empty state |
| `ordersWaitingEmpty` | "Không có đơn nào chờ xác nhận thanh toán." | right empty state |
| `ordersWaitingCountSemantics` (placeholder `count`, int) | "{count} đơn chờ xác nhận thanh toán" | screen-reader label of the red count circle |

The existing snackbar keys (`orderNewFromWaitingTransfer`, `orderNewFrom`) are reused unchanged (see the layout card).

## Tests

`test/shared/arb_completeness_test.dart` passes (all 10 files have all keys, placeholders match). No widget uses the keys yet; that is fine.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| 5 keys in 10 ARB files, generated files regenerated | `make test`, `make analyze`, `make format-check` (gates) |
| Wording | owner acceptance; "unverified" for the 9 non-`vi` languages |
