---
task: order-status-audit-log
status: passed
p0: 0
p1: 0
---

# Review: order-status-audit-log

Backend (`backend/`) plus docs. Adds schema step 12 (`order_status_log`) and hooks `OrderStatusLog.record` into every write to `orders.status` in `backend/lib/orders_api.dart`, atomically with the order's own `UPDATE`/`INSERT`, per decisions AL1-AL9 (all accepted by the owner as written — see the card). Not a new HTTP route; no API table change. CLAUDE.md edits were explicitly pre-approved by the owner for this task.

Changed: new `backend/lib/order_status_log.dart` (`Actor`, `OrderStatusLog`); `backend/lib/database.dart` (schema step 12); `backend/lib/staff_gate.dart` (`checkRequest`'s return record gained a `label` field, additive only); `backend/lib/orders_api.dart` (the core of the card — see below); `backend/lib/mock_orders_db.dart` (doc comment only); five existing test files mechanically updated for the new schema version and table; new `backend/test/order_status_log_test.dart`. Docs: `docs/runbook-local.md` (new "Ai đã đổi trạng thái đơn?" subsection, schema-version bullet list extended to 12), `CLAUDE.md` (new "Order status log" subsection, Storage/Known-limitations updates, Layout tree entry — all per the owner's approval for this task).

## Gates

| Command | Exit | Note |
|---|---|---|
| `dart analyze --fatal-infos` (backend/) | 0 | |
| `dart test` (backend/) | 0 | 1010 tests (up from 1003 after the card's first pass, 981 before the card) |
| `dart format --output=none --set-exit-if-changed` on every touched file | 0 | run per-file during development |
| `make format-check` | 0 | whole-repo, re-run on the final candidate (142 files, 0 changed) |
| `make boundaries` | 0 | |
| `make backend-analyze` | 0 | |
| `make backend-test` | 0 | 1010, re-run standalone on the final candidate |
| `make test` (Flutter) | 0 | 814, unaffected — no Flutter code touched |
| `make check` | 2 | stops at `make analyze` on the pre-existing 30-info Flutter-deprecation baseline, confirmed unrelated to this backend+docs-only change; every other gate in the chain was run and recorded individually above |

## Round 1 — code-reviewer: P0 0, P1 0, P2 5 (3 fixed, 1 fixed, 1 noted)

Verified every write to `orders.status` in `orders_api.dart` (7 sites) is either correctly logged with the right `via`/actor, or deliberately not logged per AL3 (the "cancelled→cancelled, clear a kept `paymentDueAt`" sub-case, since `status` itself doesn't change). Verified `_db.updatedRows` is captured immediately after each route's own write, before the log's own `SELECT`/`DELETE`/`INSERT` run in the same transaction. Verified schema step 12 edits no shipped step. Verified the five mechanically-bumped test files correctly distinguish "fresh raw `sqlite3.openInMemory()`" fixtures (no drop needed) from "already-`openDatabase`'d" ones (need `DROP TABLE order_status_log` added alongside the existing `staff_sessions` drop). Verified the new test file's exact-row assertions line up with AL1-AL3. Verified `StaffGate.checkRequest`'s new `label` field is additive-only (every call site accesses record fields by name).

Five P2s:
1. No test asserted the log is untouched for the specific "cancelled→cancelled, clears `paymentDueAt`" no-op sub-case (only a plain same-status no-op was tested). **Fixed:** added a dedicated test.
2. `_expireIfOverdue`'s new swallow-on-failure behavior (a lazy-expiry log-write failure is caught and logged to stderr rather than propagating) had no test. **Fixed:** added a test that drops the log table, triggers the lazy check via `renew-payment`, and confirms the order stays `awaiting_payment` (the cancel rolled back) and the route answers its own normal 409 rather than crashing.
3. The atomicity test only covered `PATCH`; the identical pattern in `create`, `confirm-payment`, `switch-to-cash`, `staff-switch-to-cash` and `renew-payment` had no test of their own. **Fixed:** turned the single test into a group with one case per route, each dropping the log table and confirming a 500 plus an unchanged order.
4. `POST /orders`'s pre-existing (not introduced by this card) check-then-insert race — two near-simultaneous POSTs with the same id could both pass the initial 409 check and both reach the `INSERT` inside the transaction — now gets a less accurate error on the loser: this card's new catch-all turned what should be 409 into the generic 500. **Fixed:** the catch block now re-checks whether the id exists after the rollback; if it does, another request's commit won the race (409, as before this card); only a genuine log-write failure (the id still doesn't exist) gets the 500. **Not independently tested:** this is a true concurrency race that the synchronous, single-isolate route handlers in this codebase cannot be made to interleave from a test (confirmed by reasoning through the control flow, same conclusion the security reviewer reached independently for a similar "racing confirms" test in an earlier card) — verified instead that the existing atomicity test (which hits the "id still doesn't exist" branch) still passes unchanged, so the fix doesn't regress that path.
5. Gate-claim precision: asked that `make check` (or at least the literal `make format-check`) be run once on the final candidate rather than only per-file checks during development. **Addressed:** see the Gates table above, which now includes a whole-repo `make format-check` and a `make check` run recorded with its actual stopping point explained.

## Round 1 — security review: see `security-order-status-audit-log.md`.

## Deferred (written down)

- **P2, defense in depth (security review):** `OrderStatusLog`'s cap-enforcement arithmetic (`excess = count - (cap - 1)`) behaves a little oddly at `cap` values of 0 or negative (the table oscillates near empty rather than truly enforcing zero), but `cap` is a server-side constant/test seam never set below 3 in this codebase and never attacker- or owner-configurable through any request. No fix; not a real risk.
- **Informational (security review):** the "cancelled→cancelled, clear `paymentDueAt`" write (a real staff cancel ending a customer's renew/switch-to-cash window) leaves no audit trail, matching AL3's literal scope ("every change of an order's **status**") since `status` itself doesn't change. Pre-existing from an earlier card, unmodified here; flagged only as a fact for the owner, not a defect.

## Unverified (owner acceptance)

Reading `order_status_log` with the `sqlite3` CLI queries added to `docs/runbook-local.md` against a real deployed database — not checkable in this session.
