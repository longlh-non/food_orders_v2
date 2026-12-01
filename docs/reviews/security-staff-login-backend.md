---
task: staff-login-backend
status: passed
p0: 0
p1: 1
---

# Security review: staff-login-backend

Reviewer: security-reviewer (the card has `securityReview: required`: new auth endpoints, token handling, a schema step). Read-only; no code run by the reviewer — gates were run by the main session (see `execute-staff-login-backend.md`). **Round 1: P0 0, P1 1. Re-review: P0 0, P1 0.**

## P1 (found and fixed) — cross-origin "simple request" bypass on `POST /staff/login`

**Entry point:** `POST /staff/login` (`backend/lib/staff_api.dart`).

`_readLoginBody` read the raw request body and `jsonDecode`d it without ever inspecting `Content-Type`. The route's doc comment argued that refusing the CORS *preflight* (`router.options('/staff/login', ...)` returns a bare 204 with no `Access-Control-*` headers) was enough to stop "a cross-origin page [from sending] a blind login guess." That argument only holds for requests that actually require a preflight. Per the Fetch/CORS spec, a cross-origin `fetch` whose `Content-Type` is one of three CORS-safelisted values (`text/plain`, `application/x-www-form-urlencoded`, `multipart/form-data`) is a "simple request" and is sent with **no preflight at all**. A cross-origin page could therefore send the same JSON text as a `text/plain` body under `mode: 'no-cors'`; the server would still decode it as JSON, validate it, and pass it to `StaffGate.checkPair`, which counts every mismatched pair toward the one shared brute-force lock used by every staff route and the export. The response is opaque under `no-cors`, so this is a pure side-effect/DoS trigger, not a credential-reading attack — but it removes the "attacker must themselves reach the backend" precondition from the already-accepted lockout risk: any ordinary website loaded by any device on the shop's wifi (a customer's phone, an ad slot, etc.) can drive the lockout on a remote attacker's behalf, with the attacker never present on the network.

**Fix:** `_readLoginBody` now rejects (plain 400, before reading `Content-Length` or any body byte) unless `Content-Type` is exactly `application/json` or starts with `application/json;` (case-insensitive, trimmed). `application/json` is not CORS-safelisted, so a genuine cross-origin JSON POST now requires a real preflight, and that preflight is the one the route's `OPTIONS` handler already refuses (unchanged). A rejected request never reaches `checkPair`, so it cannot count toward the lock — confirmed by a new test (20 wrong-content-type attempts followed by a normal login that still succeeds, i.e. is not locked out).

**Re-review confirmed:** no CORS-safelisted essence (or missing header) can pass the check; the comparison's case-insensitivity and trimming introduce no bypass or new ambiguity; the check runs strictly before the existing disabled/locked short-circuits would matter and before any body bytes are read, so the documented check ordering and the 4 KB size cap are both preserved; `application/json; charset=utf-8` (a normal client header) still works.

## Checked and clean (both rounds)

1. **Token generation.** `StaffSessions.create()` draws 32 bytes from `Random.secure()` (injectable for tests), base64url-encodes to a 43-character token, never derived from the password, clock or id.
2. **Only a hash is ever persisted.** `HMAC-SHA256(key = STAFF_ID + '\n' + STAFF_PASSWORD, token)` (hex) is the only thing written to `staff_sessions.token_hash`; no column, log line, `toString()`, or error body anywhere in scope ever holds the raw token. The HMAC key construction matches `StaffGate`'s own id/password usability rules exactly, so there is no drift between the gate and the session store.
3. **Constant-time comparisons.** Both login-credential halves (`id` and `password`, combined with non-short-circuiting `&`) and every session-hash lookup go through `constantTimeEquals`, with no early-exit `==` on secret material anywhere in `staff_sessions.dart` or `staff_gate.dart`.
4. **Brute-force lock exemptions, exactly as specified.** A present `X-Staff-Session` on the five session-accepting routes is judged alone — valid works even mid-lock, invalid is 401 and never counted. `POST /staff/login` and `GET /orders/export` give the header no exemption: wrong passwords there are counted and locked exactly as before. `POST /staff/logout` is never counted and never refused by the lock.
5. **`GET /orders/export` cannot be satisfied by a session alone** for any of the three outputs (CSV, summary, detail); it calls `checkPassword`, which never inspects `X-Staff-Session`.
6. **CORS.** The default `corsHeaders()` allow-list used by the existing menu/orders routes does not include `x-staff-id`/`x-staff-password`/`x-staff-session` and is unchanged by this diff; the two new `/staff/*` routes emit no `Access-Control-*` header at all, confirmed by tests.
7. **`crypto` dependency.** Added as a direct dependency (`^3.0.8`) for the HMAC only, matching the owner's 2026-11-26 approval; no new transitive packages beyond what already existed indirectly.
8. **Schema step 11.** Purely additive (`CREATE TABLE staff_sessions ...`), touches no shipped step (1–10 untouched), no weakened constraint elsewhere.
9. No SQL injection surface in the new/modified code (bound `?` parameters throughout), no ReDoS-capable regex, no unbounded-memory body read (the login body is capped at 4 KB via a bounded streaming read that doesn't trust `Content-Length` alone).

## Needs real-environment confirmation (not verifiable by static review or `dart test` alone)

- The Fetch/CORS "simple request" mechanics behind the P1 finding and its fix are standard, stable browser spec behavior; neither reviewer ran an actual cross-browser check (no browser tool available to either). Low risk: the logic is spec-mandated, not an edge case, but a one-time real-browser sanity check (e.g. the `curl -X POST ... -H 'Content-Type: text/plain'` repro from the original finding) would close this out with certainty.
- Whether the proxies (`dev/Caddyfile`, `deploy/docker/Caddyfile`) pass `X-Staff-Session` through and omit it from logs — unchanged by this task, carried over as "unverified" from the card's own acceptance criteria.

## Deferred

None. The one P1 found in round 1 was fixed and re-reviewed clean in the same round.
