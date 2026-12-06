---
task: public-site-customer-api-allowlist
status: passed
p0: 0
p1: 0
---

# Security review: public-site-customer-api-allowlist

Gates and checks: see `docs/reviews/execute-public-site-customer-api-allowlist.md`.

## Result: P0 0, P1 0, P2 1

**No route that only staff should reach can be reached through the customer host.** The reviewer checked both regexes against every backend route:
- Both are anchored at both ends, and `[^/]+` can't span a slash.
- `/orders/stream`, `/orders/export`, `/orders/<id>` (PATCH), `confirm-payment`, `staff-switch-to-cash`, `/staff/*` and the menu writes don't match.
- Path traversal (`..`, `%2e%2e`), a doubled or trailing slash, an uppercase path, a `%2F` in an id, and a trailing newline all end in 404.
- The backend has no `X-HTTP-Method-Override` handling, so a POST stays a POST.
- An id of `..` is accepted by `[^/]+`, but the backend treats it as an unknown order. Nothing staff-only can be reached that way.
- `route` is needed and correct: without it Caddy sorts `respond` ahead of `reverse_proxy`. The cross-site 403 and the 64 KB limit apply to every request, including the ones that end in 404. A matched `reverse_proxy` is terminal, so the final `respond 404` only runs for unmatched requests.
- `header_up -Authorization`, `flush_interval -1` and the absence of `trusted_proxies` are kept. `X-Order-Key(s)` and `X-Forwarded-For` behave as before.
- Net effect: the customer host can no longer reach `/staff/login`, so the global 429 lock can't be triggered from it, and the export and the password-header routes are gone from it too.

## Deferred (P2)

- **A stricter order id class,** for example `[A-Za-z0-9_-]{1,64}`, would remove the reliance on the backend treating the id as opaque. Check the id format in `order_api_client.dart` first, so existing ids don't break. Optional.

## Unverified (owner must test)

- `caddy validate` and `caddy adapt --pretty` on both files.
- The curl list. **Must answer 404 from Caddy** on the customer host: `POST /api/staff/login`, `GET /api/orders`, `GET /api/orders/stream`, `GET /api/orders/export?month=2026-12`, `PATCH /api/orders/x`, `POST /api/menu`, `PATCH /api/menu/x`, `POST /api/orders/x/confirm-payment`, `POST /api/orders/x/staff-switch-to-cash`, `HEAD /api/menu`, `POST /api/menu` with `X-HTTP-Method-Override: PATCH`, `GET /api/images/..%2f..%2fx`, `GET /api/Images/a.png`, `POST /api/orders/a%2Fb/switch-to-cash`, `GET /api/menu/`. **Must work as before:** every allowed route, including a live `/api/my-orders/stream`, and the same staff calls on the restaurant host. Also `Sec-Fetch-Site: cross-site` gives 403, and a body over 64 KB gives 413.
- The browser: the app works fully, and the service worker sends no HEAD or OPTIONS.
- Until the gate is removed, an unauthenticated request still gets 401 from the gate on the customer host.
