---
task: qr-static-backend-transitions
status: passed
p0: 0
p1: 0
---

# Review: qr-static-backend-transitions

Backend-only (`backend/`). Wires the `bank_transfer_static` (no-amount QR) payment method through the routes that an earlier card (`qr-static-backend-schema-and-create`, done/) left as placeholders: `confirm-payment`, both switch-to-cash routes, and the staff `PATCH /orders/{id}` handler's `paid`/`awaiting_payment` rules — per decisions QS2, QS8, QS13 (`qr-static-api-contract`, done/) and SF6, SF13, SF16, SF17 (`status-finished-contract`, done/). Also normalizes `bank_transfer_static` to `bank_transfer` for the two Excel reports (QS8). `renew-payment`, `payment-qr`, the expiry sweep and the lazy expiry check were deliberately left untouched — they already refuse/ignore a static order by construction (no `paymentDueAt` to expire or renew), confirmed by both reviewers.

Changed: `backend/lib/orders_api.dart`, `backend/lib/orders_report.dart`; `backend/test/orders_static_qr_test.dart`, `backend/test/orders_report_test.dart`, `backend/test/orders_export_api_test.dart` (extended); new `backend/test/orders_payment_static_transitions_test.dart`. Not touched: Flutter code, schema, `/payment-info`, `STATIC_QR_IMAGE`, the audit log (all per the card's non-goals). Not part of this task, pre-existing and unrelated: an uncommitted edit to `docs/deploy.md` from before this session started (flagged to the owner separately; confirmed by the code-reviewer as not referencing anything this card touches).

## Gates

| Command | Exit | Note |
|---|---|---|
| `dart analyze --fatal-infos` (backend/) | 0 | |
| `dart test` (backend/) | 0 | 981 tests (up from 944 before this card: 34 new in `orders_payment_static_transitions_test.dart`, 1 renamed/split in `orders_static_qr_test.dart`, 2 extended in `orders_report_test.dart`, 1 new in `orders_export_api_test.dart`) |
| `dart format --output=none --set-exit-if-changed` on every touched file | 0 | run per-file, not whole-repo `make format-check` |
| `make boundaries` | 0 | |
| `make backend-analyze` | 0 | re-run standalone after the fix round |
| `make backend-test` | 0 | re-run standalone after the fix round, 981 |
| `make check` | 2 | stops at `make analyze` on the pre-existing 30-info Flutter-deprecation baseline, unrelated to this backend-only change; `format-check` and `boundaries` (steps before it in the chain) passed; `backend-analyze`/`backend-test` (steps after it) were run standalone and recorded above |

## code-reviewer: P0 0, P1 0, P2 2 (one fixed, one not a finding)

Traced the `isOldTransfer`/`isAnyTransfer` split through every branch of the PATCH handler by hand against the card's rules table and found it fully correct, including precedence (same-status no-op first, then cancelled-is-final, then the method-fit checks, with the "cancelled wins over method-fit" ordering preserved). Confirmed the guarded-`UPDATE`-matches-the-row's-own-method fix in `_switchToCash` and `confirm-payment` is complete, and that `renew-payment` is correctly left hardcoded to the old method by design (not oversight) since `_isExpired`/`_inRenewWindow` already exclude static orders structurally. Confirmed `payment-qr`'s broadened `_isLiveAwaiting` is still safely gated by its separate `due == null` check. Confirmed the sweep and lazy check exclude static orders by their own SQL filter, not by accident. Confirmed `report_summary.dart`/`report_detail.dart` never see the raw `bank_transfer_static` string — `orders_report.dart` normalizes it first and that's the only call path. No double-read-of-a-`Response`-body bugs found in the new/changed tests (a real bug class in this codebase).

Two P2s:
- A test named "two racing confirms" didn't actually exercise interleaved requests (the route handlers here are synchronous between read and write, so the two calls resolve sequentially within the list-literal evaluation, not concurrently) — the assertion itself was still correct, just the framing overclaimed what was tested. **Fixed:** renamed and commented to say exactly what it exercises and why, without changing the assertion.
- Flagged the uncommitted `docs/deploy.md` edit as worth double-checking — confirmed (by the main session, which has the full session history) to be pre-existing, unrelated work from before this card started, already flagged to the owner separately. Not a finding against this card.

Also noted (process, not a code issue): raw gate output should be captured verbatim rather than summarized to a reviewer — addressed in this report's Gates table above, which lists the commands actually run in this session.

## Security review: see `security-qr-static-backend-transitions.md`.

## Deferred (written down)

- **P2, optional hardening (security review):** the staff PATCH's final guarded `UPDATE orders SET status=?, payment_due_at=NULL WHERE id=? AND status=?` doesn't also pin `payment_method` in its `WHERE`, unlike `_switchToCash`/`confirm-payment`. Not exploitable today — the codebase relies on "no `await` between a route's DB read and DB write" to make every guard atomic in this single-isolate, synchronous-sqlite3 process (verified true for every route by reading each one), and the only other writer of `payment_method` (`_switchToCash`) only fires from `awaiting_payment`/`cancelled`, states where a concurrent PATCH write wouldn't be racing on the method anyway. Low-cost follow-up if wanted: add `AND payment_method = ?` (bound to the just-read method) to that one `UPDATE`, matching the existing pattern, to make the guard explicit in SQL rather than implicit in control flow. Not part of this card; noted for a future task if the owner wants it.

## Unverified (owner acceptance)

Excel rendering the static order under "Chuyển khoản" exactly as a human would expect when opened in real Excel — the automated tests confirm the underlying data (amount, column, day) is correct via `xlsx_test_reader.dart`, but actually opening the file in Excel is owner acceptance, unverified by agents (per CLAUDE.md).
