---
task: staff-login-backend
status: passed
p0: 0
p1: 1
---

# Review: staff-login-backend

Backend-only (`backend/`). New: `lib/staff_sessions.dart` (`StaffSessions`: create/validate/revoke, HMAC-SHA256 hashing, 20-session cap, expiry purge), `lib/staff_api.dart` (`POST /staff/login`, `POST /staff/logout`), `test/staff_login_test.dart`. Modified: `lib/staff_gate.dart` (session-aware `check`, password-only `checkPassword` for the export), `bin/server.dart` (Cascade wiring, startup line, wipes sessions at start), `lib/database.dart` (schema step 11), `lib/orders_api.dart` (uses the gate's session-aware check), `pubspec.yaml`/`.lock` (`crypto` added as a direct dependency, owner-approved 2026-11-26), and five existing test files adjusted for the new gate signature / schema numbering (`menu_api_test.dart`, `orders_api_test.dart`, `orders_payment_test.dart`, `schema_step10_test.dart`, `status_finished_migration_test.dart`). `CLAUDE.md` and this task card were also updated to document one settled deviation from the archived `staff-login-contract.md`: sessions are now wiped unconditionally on every backend restart (simpler and strictly safer than the original "survive unless the HMAC key changes" plan); the contract, `CLAUDE.md` and the code all agree on this, so it is not a finding. Not in scope and left untouched: `docs/deploy.md` (an unrelated, already-uncommitted owner edit; see note to the owner below).

## Gates

| Command | Exit | Note |
|---|---|---|
| `make backend-analyze` | 0 | |
| `make backend-test` | 0 | 945 tests (up from 941 before the P1 fix's 4 new tests) |
| `make boundaries` | 0 | |
| `dart format --output=none --set-exit-if-changed` on every touched file | 0 | run per-file, not whole-repo `make format-check` |
| `make test` (Flutter) | 0 | 774 tests; unaffected, no Flutter code touched |
| `make analyze` (Flutter) | 2 | pre-existing baseline: exactly 30 `deprecated_member_use` infos on `package:flutter/material.dart`, unrelated to this backend-only change |
| `make check` | 2 | stops at the `make analyze` baseline above (`make: *** [Makefile:30: analyze] Error 1`); the other gates were run and recorded individually above, not claimed via this combined run |

## Round 1 — code-reviewer: P0 0, P1 0, P2 3

Traced the card's required-test list line by line against `staff_login_test.dart` and found it complete: login success shape/expiry/`lifetimeSeconds`, the shared 401 body, 403 disabled, the full 400 matrix (including `deviceLabel` edge cases), the 4 KB cap via both declared `Content-Length` and a streamed-chunks path, the lock sharing one counter with password headers (valid session works during a lock; wrong tokens never count), the 16 h expiry boundary (`isAfter`, strict), logout semantics including multi-session independence, the 20-session cap (21st evicts the oldest, table never exceeds 20), the restart-wipes-everything matrix (same/different password/different ID, plus A→B→A), hash-only storage, token-never-leaks checks (including `toString()`), `constantTimeEquals` usage with no short-circuit, the five session-accepting routes × {session / password / neither / invalid-session-overrides-valid-password / ended / disabled / gate-before-body}, export's session-is-never-enough behaviour, and the CORS-preflight documentation tests. Schema step 11 only adds a new table (steps 1–10 untouched). The five modified existing test files were adapted, not weakened — the password-only path is byte-for-byte the old gate logic.

P2s (all cosmetic, fixed in Round 2 — see below): a stale test name in `status_finished_migration_test.dart` (asserted version 11, named "...ends at version 10"); a stale comment in `orders_api_test.dart` (didn't mention schema steps 10/11); the export's "200 with the password headers" test only covered CSV and `detail`, not `summary` (low practical risk, since `checkPassword` runs identically before any report-type branching, but a gap against the card's literal test list).

## Round 1 — security-reviewer: P0 0, **P1 1**

**P1 — `POST /staff/login` reachable via a cross-origin browser "simple request", bypassing the intended CORS mitigation.** `_readLoginBody` never checked `Content-Type` before `jsonDecode`-ing the raw bytes. The route's own `OPTIONS` handler refuses a cross-origin *preflight*, but a "simple" request (e.g. `fetch(..., {mode:'no-cors', headers:{'content-type':'text/plain'}})`) skips preflight entirely under the Fetch/CORS spec and would still reach `StaffGate.checkPair`, counting toward the shared brute-force lock. This widened the already-accepted "anyone on the wifi can lock out logins" risk to any unrelated page loaded by any device on the shop's network — no attacker presence or direct request needed. Confirmed by independent code reading before fixing.

Everything else the security reviewer checked (token randomness/independence, hash-only persistence via HMAC keyed on id+password, constant-time comparisons for both login halves and session-hash lookup, the lock's exemption rules for the five session routes vs. `/staff/login`/`/orders/export`, CORS on the five existing staff routes left unchanged and still not allowing `x-staff-session` through preflight, no CORS middleware on the two new `/staff/*` routes, the `crypto` dependency scope, schema step 11) came back clean.

## Fix (same round)

`backend/lib/staff_api.dart`: `_readLoginBody` now rejects (400, before reading any body bytes) unless `Content-Type` is `application/json` or starts with `application/json;` (case-insensitive, trimmed). `application/json` is not one of the three CORS-safelisted "simple request" content types, so a genuine cross-origin JSON POST now requires a real preflight — which the existing, unchanged `router.options('/staff/login', ...)` already refuses. Doc comments updated to explain why the content-type check is what actually makes the preflight-refusal protection work. `backend/test/staff_login_test.dart`: added three tests (the simple-request gap closes for `text/plain`/form/`multipart`/missing/near-miss content types, a `; charset=...` suffix is still accepted, a wrong content type never counts toward the lock); updated the shared `_Rig.send()` test helper to default `content-type: application/json` when a body is given (so ~40 pre-existing tests keep exercising body-shape validation instead of being short-circuited by the new gate; the two raw-`Request` tests for "disabled/locked answers before the body is read" bypass this helper and are unaffected since those checks run before the content-type gate; the one manually-streamed 4 KB-body `Request` got its own explicit header so it still tests the no-`Content-Length` path). Also fixed the three P2s: renamed the stale test in `status_finished_migration_test.dart`; updated the stale schema-step comment in `orders_api_test.dart`; added a `shopSettings`-configured `_Rig` and a new test proving `report=summary` also answers 200 with the password headers.

## Re-review — code-reviewer: P0 0, P1 0, P2 0

Re-read `staff_api.dart` and `staff_login_test.dart` fresh. Confirmed the content-type check runs before `req.contentLength`/`req.read()` and before the route's disabled/locked short-circuits are even reached by a real request (ordering preserved); confirmed the new tests exercise exactly what they claim, including that a bad content type never reaches `checkPair` and so never counts toward the lock; confirmed the `_Rig.send()` default doesn't mask any existing test's intent (the two direct-`Request` disabled/locked tests and the streamed-4KB test were individually checked). All three P2 fixes verified correct (test name matches its assertion; comment lists steps 10 and 11; the new summary-report test builds its own `ShopSettings`-configured rig rather than reusing the unconfigured one, and `_shopEnv` satisfies every `ShopSettings` validation rule).

## Re-review — security-reviewer: P0 0, P1 0

Re-read `staff_api.dart` fresh and confirmed the fix fully closes the gap: no CORS-safelisted content type (or missing header) can pass the check; `application/json` is not safelisted, so a real cross-origin JSON POST is forced into the preflight path, which the unchanged `OPTIONS` handlers still refuse with no `Access-Control-*` headers; the check is case-insensitive and trimmed with no new parsing ambiguity (a value that would satisfy the check can never also parse to a safelisted MIME essence); a rejected request never reaches `checkPair`, confirmed against the new "never counted toward the lock" test. No new issue introduced by the fix.

## Deferred (written down)

None — all P1 and P2 findings from both rounds were fixed in this same round.

## Note to the owner (out of scope for this task)

`docs/deploy.md` has an unrelated, already-uncommitted edit (present before this task started) that replaces the `SSH_USER` placeholder in the Droplet setup steps with what looks like a real username, and does so inconsistently — one line (`install -m 600 -o SSH_USER -g quan38 ...`) still has the old placeholder half-substituted, which would fail as written. Left untouched since it's outside this card's scope (`backend/`), but flagging since it may be unfinished work and may contain something you didn't mean to commit.

## Unverified (owner acceptance)

The proxies (`dev/Caddyfile`, `deploy/docker/Caddyfile`) pass `X-Staff-Session` through and don't log it — unchanged by this task, not re-verified here. Real-browser confirmation of the Fetch/CORS "simple request" mechanics behind the P1 fix (standard, well-documented spec behavior; not independently run in a browser by either reviewer).
