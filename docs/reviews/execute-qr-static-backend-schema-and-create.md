---
task: qr-static-backend-schema-and-create
status: passed
p0: 0
p1: 0
---

# Review: qr-static-backend-schema-and-create

Changed (all under `backend/`): `lib/database.dart` (schema step 10 and the step-list comment), `lib/orders_api.dart` (`bank_transfer_static` in `paymentMethods`; `statusPaid` and `paid` in `orderStatuses`; the named constant `bankTransferSuspendedForNewOrders = true` and the constructor seam `bankTransferSuspended`; the new `imagesDir` constructor parameter; the POST handler and `_orderProblem`; `GET /payment-info`; the PATCH-to-`paid` refusal), `bin/server.dart` (passes `imagesDir` to `OrdersApi`), two new tests (`test/schema_step10_test.dart`, `test/orders_static_qr_test.dart`) and edits to nine existing tests (version numbers 9 -> 10, titles, the `bankTransferSuspended: false` seam where a test uses the old transfer, and one set in `mock_orders_test.dart` pinned explicitly to `{'cash','bank_transfer'}`). No Flutter code, no `CLAUDE.md`, no other card except two follow-up notes added to `qr-static-docs` and `qr-static-shared-model-client`, and not `docs/deploy.md` (the owner's separate uncommitted edit). The transition routes, reports and the mock generator for the new method are `qr-static-backend-transitions`.

## Gates

| Command | Exit | Note |
|---|---|---|
| `make backend-analyze` | 0 | |
| `make backend-test` | 0 | 826 tests |
| `make format-check` | 0 | |
| `make boundaries` | 0 | |
| `make analyze` | 2 | exactly 30 infos, the pre-existing baseline; no Flutter code changed |
| `make test` | 0 | 774 tests |
| `make check` | 2 | stops at `make analyze` on the baseline above; the later gates were run separately (rows above). Not claimed as passed. |

All gates were re-run by the main session after the executor finished; nothing changed afterwards except the two follow-up notes in cards.

## code-reviewer: P0 0, P1 0, P2 4 (informational)

Step 10 is a new step that leaves steps 1-9 alone: one transaction, ROLLBACK and rethrow on failure, the same seven columns, types, NOT NULLs and PRIMARY KEY as step 1 plus step 7, the CHECK listing `cash`, `bank_transfer` and `bank_transfer_static`, the copy of all seven columns in `ORDER BY rowid`, drop, rename, version 10; there is no index, trigger or view on `orders` to recreate; 8 -> 9 -> 10 in one open and a second open are covered. POST checks run 400, then the suspension (exact `bank_transfer` only), then the "not set up" 503s, then 409 duplicate, then 503 full, with fixed strings that echo nothing; static needs `awaiting_payment`, a total above 0 and gets `paymentDueAt` null; `paid` is never accepted by POST. The suspension is one named constant (default true) with a constructor seam a request cannot flip. `/payment-info` adds `staticQrImage` only when set up (key absent otherwise), independent of `transferEnabled`, `no-store`, checked on every answer with the same `isServableImageFile` as the images route. PATCH to `paid` is refused after the staff check, the 404 and the cancelled-final rule, with the same-status no-op first. `imagesDir` passed from `server.dart` is the same folder object as the images route. The main session also scanned the changed lines of the existing tests: only version numbers, titles, the suspension seam and the one stricter set pin changed; no assertion was weakened and none skipped.

## Security review: see `security-qr-static-backend-schema-and-create.md`.

## Deferred (written down)

- A static order that is `awaiting_payment` can be PATCHed by staff to `preparing` or `finished` and back (`isTransfer` is true only for `bank_transfer`); the PATCH rules for the new method belong to `qr-static-backend-transitions`, whose tests must pin the behaviour.
- Until `qr-static-backend-transitions` runs, a `bank_transfer_static` order is not counted as "Chuyển khoản" in the Excel reports (that card has the change and the test). **Do not switch on the customer side before it ships.**
- The mock generator and seed tool still produce only `cash` and `bank_transfer` orders (correct for this card).
- Follow-up notes were added to `qr-static-docs` (a neutral file name for the QR image, because `GET /payment-info` now publishes the name; the irreversible steps 9 to 12 and the backup) and to `qr-static-shared-model-client` (confirm the stream parser skips one unparsable order).

## Unverified (owner acceptance)

Step 10 on a copy of the owner's real `orders.db` after a dated backup (it cannot be undone); the failure-injection test proves rollback after the copy, not a failure before it; nothing was checked against a running app. Do not deploy before the restaurant and customer cards (the apps do not know `bank_transfer_static` or `paid` yet).
