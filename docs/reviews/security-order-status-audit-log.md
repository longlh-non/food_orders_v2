---
task: order-status-audit-log
status: passed
p0: 0
p1: 0
---

# Security review: order-status-audit-log

Reviewer: security-reviewer (the card has `securityReview: required`: "it records identities and sits inside every status-changing path"). Read-only; gates were run by the main session (see `execute-order-status-audit-log.md`). **P0 0, P1 0.** One P2 (defense in depth, not a concrete exploit) and one informational note, neither requiring a fix.

## The privacy rule (AL6) — the main thing checked, confirmed clean

Traced the full data flow for every field that can end up in `order_status_log`:

- **Session id vs. token.** `StaffSessions.validate()` returns `StaffSession(id: row['id'], label: row['device_label'])`, where `id` is the `staff_sessions` table's own locally-generated public id — never `token_hash`, and the raw token itself exists only transiently in `create()`'s local scope and the one-time login reply, never reachable from this code path at all. `StaffGate.checkRequest()` propagates exactly `session.id`/`session.label`. `_staffActor()` in `orders_api.dart` reads only `gated.sessionId`/`gated.label`. `Actor` has a private constructor; its only public constructors are three no-identity consts (`customer`, `system`, `staffPassword`) and `Actor.staffSession(sessionId, label)` — no code path anywhere constructs an `Actor` from a header, the request body, or an IP address.
- **Device label.** Flows `staff_sessions.device_label` → `StaffSession.label` → `checkRequest`'s `label` → `Actor.label` → a bound `?` SQL parameter. No string interpolation; no re-validation needed (it was already validated at login by an earlier card) or unsafe re-escaping. Storing the same already-stored value in a second table (with no HTTP route reading it — `sqlite3`-CLI-only) exposes nothing new.
- **Atomicity as a security property.** `_atomically()` (`BEGIN IMMEDIATE` / `COMMIT` / `ROLLBACK`-and-rethrow) really rolls back the order's own write if the log insert throws — confirmed by tracing the PATCH and `_cancelIfOverdue` call sites and by the dedicated tests that drop the log table and assert the order's `status` column is literally unchanged afterward (now one such test per route, added in the fix round). A broken audit log can't silently let a status change happen unrecorded.
- **The ring-buffer cap.** The `COUNT`/`DELETE`/`INSERT` sequence runs inside the same transaction as the triggering write, so a crash can't leave the table over-cap or half-deleted independent of that transaction's own atomicity. `excess` can't go pathological: a negative or zero bind value to `DELETE ... LIMIT ?` is simply a no-op in SQLite, confirmed by reasoning and by the passing cap test (cap 3, 5 inserts, exactly the newest 3 survive).
- **No new unauthenticated capability.** `_expireIfOverdue`'s new swallow-on-failure behavior only changes what happens when the audit-log write for a *lazy* expiry fails (the order stays `awaiting_payment` for that tick, retried later) — it doesn't change which caller or route can reach this code, and `StaffGate`'s check/checkPassword/checkPair logic is otherwise untouched; the only change there is the additive `label` field on `checkRequest`'s return record, consumed only by the new `_staffActor`.

## P2 (defense in depth, not a concrete exploit) — ring-buffer cap at extreme edges

`excess = count - (cap - 1)`: for a configured `cap` of 0 or negative, the table oscillates near-empty rather than truly enforcing the configured size — not a crash, not unbounded, not attacker-triggerable (`cap` is a server-side constant or test seam, never derived from a request), and never actually configured below 3 anywhere in this codebase (`maxOrderStatusLogRows` is 50,000 in production). No fix needed.

## Informational (not a new issue, pre-existing and out of this card's stated scope)

The "cancelled→cancelled, clear a kept `paymentDueAt`" write (a real staff cancel that ends a customer's renew/switch-to-cash window, from an earlier card) leaves no audit trail, since `orders.status` itself doesn't change and AL3 only covers status changes. A security-relevant side effect with no record — an owner/future-card decision, not a defect in this implementation.

## Needs real-environment confirmation

None beyond what's already noted in the execute report — this diff adds no new network-reachable surface and no new owner-acceptance item of its own.
