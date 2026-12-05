---
executor: task-executor
scopes: [backend]
workKinds: [backend, quality-gate]
blockedBy: [order-key-backend]
securityReview: required
---

# Backend: `GET /orders` and `GET /orders/stream` need a staff session

Planned 2026-12-04. Contract and decisions PS-10 and PS-11 in `public-site-contract`. Runs after `order-key-backend` (same file, and the customer must have `/my-orders` before the full list closes). Security review required: endpoint authentication, the hijacked SSE route.

## Sources

`backend/lib/orders_api.dart` (`GET /orders`, `GET /orders/stream` and its hijack, `_events`), `backend/lib/staff_gate.dart` (`check`, `checkRequest`, the session rule: a present `X-Staff-Session` is judged alone, never counted, never refused by the lock), `backend/lib/staff_sessions.dart` (`validate`, expiry), CLAUDE.md "Staff session", tests `orders_api_test.dart`, `staff_gate_test.dart`, `staff_api_test.dart`.

## Goal

1. A gate method for **session-only** routes (name it in the code, e.g. `checkSessionOnly(req)`): staff routes disabled -> 403; `X-Staff-Session` missing, unknown, expired or ended -> the fixed 401; the password headers are **ignored** (PS-10 default; if the owner chose "session or password", use `checkRequest` instead and add the lock tests). Never counted toward the lock and never 429.
2. `GET /orders` calls it first; otherwise unchanged (newest 500).
3. `GET /orders/stream` calls it **before** `request.hijack` (a refused request is a normal 401/403 response). After the hijack, at each event and each 30 s ping the session is validated again; when it is no longer valid (expired, logged out, backend restart) the server closes the connection (PS-11). The token is never written to the stream.
4. Startup and logs: nothing new printed; the token is never logged.

## Non-goals

The customer routes (`order-key-backend`), the restaurant app (`order-privacy-restaurant-feed`), the export (keeps the password headers).

## Tests written with the change

- `GET /orders`: no header 401; password headers only 401 (PS-10 default); unknown / expired / ended session 401; valid session 200; disabled staff routes 403; during a password lock a valid session still gets 200 and an invalid one 401, never 429; wrong sessions are never counted (20 wrong, then a correct login works).
- `GET /orders/stream`: same answers before the hijack; a valid session receives events; after `POST /staff/logout` of that session, and after the injected clock passes the expiry, the connection is closed by the next event or ping (ping interval injectable in tests).
- The token appears in no stream bytes and no captured log.
- Every existing test that read `GET /orders` without a session is updated to sign in (each listed in the review).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Behaviour as listed | `make backend-test` exit 0 (gate) |
| Gates | `make backend-analyze`, `make format-check` exit 0 |
| No route got looser; the session rule (no count, no 429) is kept; the list and the stream are unreachable without a valid session | `security-reviewer` (review) |
| A real restaurant tablet keeps its stream for a whole shift and is dropped at session end | owner acceptance, "unverified" until done |

## Deploy note

From this card on, the restaurant app of `main` can't load orders until `order-privacy-restaurant-feed` ships. Release the backend and both apps together (deploy order in CLAUDE.md).
