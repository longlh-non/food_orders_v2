---
task: status-finished-restaurant
status: passed
p0: 0
p1: 0
---

# Security review: status-finished-restaurant

This is an independent `security-reviewer` review of the candidate recorded in `docs/reviews/execute-status-finished-restaurant.md`.

## Gates

Same as the execute review:
- `make format-check`: 0
- `make boundaries`: 0
- `make test`: 0 (918 tests)
- `make analyze`: 2. It reports only the local-SDK `material.dart` deprecation baseline, so it is **not passed locally**; CI decides.

## Round 1 (P0 0, P1 0, P2 2)

1. **Stale confirmation.** The cancel or check-payment dialog was built from the snapshot the card was drawn from, and it sent after Yes without checking the order again. Consequences:
   - a paid order could be cancelled without the "may have paid" note;
   - `cancelled` → `cancelled` could be sent on an order the expiry had just cancelled, which clears `paymentDueAt` and ends the customer's renew/switch window.
2. **Double tap.** A second tap in the same frame could open a second dialog, and `_doPaymentAction` had no busy check on entry. This was harmless, because the backend's guarded update stops a second write.

**Checked and clean:**
- The token never shows in text, logs, errors or URLs.
- Every status path goes through `runStaffAction`, with the session header only.
- No loop or retry can hammer PATCH. Session requests never count toward the lock anyway.
- `allowedTargets` offers nothing more than the backend allows.
- Every cancel shows the "can't be changed back" line.

## Re-review 1 (P2 1 new)

- Finding 2 is closed.
- Finding 1 is mostly closed, but the clock-expiry comparison used one clock reading for both copies of the order. A transfer whose deadline passed while the dialog was open could still be sent.

## Re-review 2 (P0 0, P1 0, P2 0)

- **Closed.** The expiry state is now taken before the dialog and compared after Yes, and a regression test covers it.
- **Inherent, not a finding.** About one network round trip remains between the check and the server write. The server's staff gate, guarded update and 409 rules enforce the outcome.

## Unverified

- How the dialogs race against the live stream in a real browser.
- Whether `OrderApiClient` puts a timeout on PATCH. If it doesn't, a request that never answers keeps the card busy until reload.
