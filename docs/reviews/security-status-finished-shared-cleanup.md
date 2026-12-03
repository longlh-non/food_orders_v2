---
task: status-finished-shared-cleanup
status: passed
p0: 0
p1: 0
---

# Security review: status-finished-shared-cleanup

An independent `security-reviewer` checked the candidate recorded in `docs/reviews/execute-status-finished-shared-cleanup.md`. Gates: format-check 0, boundaries 0, test 0 (920 tests). Analyze exited 2, but only from the local-SDK `material.dart` deprecation baseline, so it is **not passed locally**; CI decides.

## Result: P0 0, P1 0, P2 0

### Can a client inject the removed statuses?
No:
- The backend only knows `awaiting_payment, preparing, paid, finished, cancelled`.
- POST pins method and status together, and PATCH is staff-only.
- Schema step 9 rewrote the stored rows.

Only a rolled-back backend or a hand edit with `sqlite3` could send `ready` or `delivered`.

### What happens to a bad order in a reply
- **`fetchOrders`:** each order is parsed separately (`_parseOrder` catches everything). A bad one costs only itself. A body that is not a list is caught by `init()`/`refresh()`, and the cache is kept.
- **`streamUpdates`:** a bad event is skipped without reaching the outer catch, so there is no reconnect and the following events still arrive.
- **`_orderCall`** (the six order-returning calls): parse errors become a fixed "invalid order" message. The cache is merged only after a parse succeeds, and the UI shows fixed texts.
- **Exhaustive switches:** all compiler-checked or with an explicit default.

### Out of scope, not counted (for `qr-static-shared-model-client`)
The current backend already sends `paid` and `bank_transfer_static`, which the app's enums don't know yet. Through the same skip path:
- such orders are hidden from the restaurant screen;
- an update to `paid` is skipped, so the card keeps its old status;
- the `confirm-payment` reply for a static order reads as "invalid order".

The model-client card closes this.

### Hardening idea
Refresh, or mark the card stale, when an event for a known id fails to parse.
