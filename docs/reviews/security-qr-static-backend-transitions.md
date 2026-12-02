---
task: qr-static-backend-transitions
status: passed
p0: 0
p1: 0
---

# Security review: qr-static-backend-transitions

Reviewer: security-reviewer (the card has `securityReview: required`: payment routes and PATCH rules). Read-only; gates were run by the main session (see `execute-qr-static-backend-transitions.md`). **P0 0, P1 0.** One defense-in-depth observation, not scored as a finding (no concrete exploit).

## Checked and clean

1. **`_isLiveAwaiting` generalization.** Now true for either transfer method when `status == awaiting_payment`. For `bank_transfer_static`, `paymentDueAt` is always null (set at POST, never written otherwise), so "live" correctly means "always true while awaiting_payment, false once it moves to `paid` or anywhere else." A `paid` static order is a distinct status value and is never "live awaiting" — confirmed against the test matrix for both switch routes.
2. **Guarded-`UPDATE` race safety.** `_switchToCash` and `confirm-payment` now guard on the order's own just-read `paymentMethod`/`paymentDueAt` rather than a hardcoded literal, pinning every mutable column relevant to the transition. Traced why this is airtight in this codebase: every route with a guarded write is synchronous between its DB read and DB write (no `await` in that span), and Dart's single-isolate event loop runs each such critical section to completion before another request's handler can start — so a "race" always resolves to one write succeeding and the other's guard matching zero rows (409). Confirmed by the "two confirms back to back" test.
3. **PATCH asymmetry is intentional and bounded.** `bank_transfer_static` can round-trip `awaiting_payment ↔ paid/preparing/finished` freely from PATCH (QS13/SF16); the old `bank_transfer` still cannot reach `awaiting_payment` via PATCH; cash still cannot reach `paid`. The cancelled-is-final check runs unconditionally before any of these method-fit rules, so a cancelled order of either kind can never be revived through this new flexibility. The method itself is never written by PATCH.
4. **Accepted-risk match, not widened.** The card's own accepted risk ("the customer `switch-to-cash` route has no time limit and no authentication for a static order, since it never expires") was verified to match the code exactly: the only admission path into the customer route is `_isLiveAwaiting`, i.e. `status == awaiting_payment`; a `paid` static order has a different status and is correctly never switchable by the unauthenticated customer route. This diff turns on exactly the capability the card describes — before it, static orders simply couldn't be switched at all (the old hardcoded guard excluded them), so nothing already-accepted got broader than documented.
5. **Report normalization has no new trust boundary.** `finishedOrders()` filters on `status == 'finished'` before the method-normalization ternary ever runs, so a non-finished (`paid`, `awaiting_payment`) static order cannot leak into either Excel report's totals regardless of method.
6. **Generic checks:** no SQL built from request data (all `?` placeholders); every new/changed 409 body is a fixed string with nothing reflected from the request; the staff-gate-before-body-before-lookup ordering in PATCH is unchanged.

## Not re-raised (already-accepted, unchanged by this diff)

No authentication on the customer payment routes (any device that knows an order id can act on it); the staff gate's own mechanics (session vs. password headers, lockout — reviewed and shipped separately in `staff-login-backend`); prices trusted from the client (MENU-DB3, unrelated).

## Deferred (defense-in-depth, not a finding)

The staff PATCH's final guarded write pins `id` and `status` but not `payment_method`, unlike `_switchToCash`/`confirm-payment`. No concrete exploit today — it relies on the same "no `await` between read and write" invariant verified true for every route in this codebase — but it's an implicit assumption rather than an explicit SQL guard, and would silently stop holding if DB access ever became async or handlers ever ran across isolates. Noted in the execute report as an optional low-cost follow-up (add `AND payment_method = ?` to that one `UPDATE`); not required to ship this card.

## Needs real-environment confirmation

Whether a banking app or Excel renders the static order's QR/report rows exactly as expected — owner acceptance, unrelated to and unchanged by this diff's correctness.
