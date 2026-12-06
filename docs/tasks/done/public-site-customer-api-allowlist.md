---
executor: task-executor
scopes: [dev-infra]
workKinds: [infra]
blockedBy: [order-key-backend, staff-orders-feed-backend, order-abuse-limits-deploy-config]
securityReview: required
---

# Proxy: the customer host forwards only the customer routes

Planned 2026-12-04. **Only if the owner answers yes to PS-17** in `public-site-contract`; if no, this card is dropped and removed from `blockedBy` of `public-site-remove-customer-gate` (the owner's answer is quoted in that card). Runs after `order-abuse-limits-deploy-config` only because both edit the Caddyfiles. Security review required (proxy, network exposure).

## Why

Both hosts proxy all of `/api/*` to the same backend. Once the customer host has no gate, everything the backend serves is reachable from the internet through it: `POST /staff/login` (anyone can keep the staff login and the export locked with wrong passwords, the global 429 lock), the staff password headers on every staff route, `GET /orders/export`, `PATCH /menu`. The restaurant host keeps its gate (PS-18), so staff traffic goes there. The customer app needs only the routes below.

## Sources

`deploy/Caddyfile` and `deploy/docker/Caddyfile` (kept in sync by hand; customer host block: `handle_path /api/*`, the cross-site guard, the 64 KB body limit, `reverse_proxy`), CLAUDE.md API table as written by `public-site-contract`, `lib/shared/api/order_api_client.dart` and `lib/customer/api/payment_client.dart` (the calls the customer app makes; the image download uses `/api/images/<file>`).

## Goal

In the **customer** host block of both files, inside `handle_path /api/*`, forward only (method and path after the `/api` strip):

- `GET /menu`, `GET /toppings`, `GET /images/*`, `GET /payment-info`
- `POST /orders`
- `GET /my-orders`, `GET /my-orders/stream`
- `POST /orders/*/switch-to-cash`, `POST /orders/*/renew-payment`, `GET /orders/*/payment-qr`
- `OPTIONS` is **not** needed (same origin) and is not forwarded.

Everything else on the customer host answers 404 from Caddy (fixed, no body from the backend). Use named matchers; keep the cross-site 403 and the 64 KB limit **before** the forward; keep `flush_interval -1` for the stream. A comment says the list must change with the customer app and the CLAUDE.md API table. The restaurant host block is not changed.

Watch for: Caddy path matchers are case-sensitive and match the decoded path; `*` in the middle of a path matches `/` too (`/orders/a/b/switch-to-cash`); the backend still decides on the id, so that is harmless, but say so in the comment. Check the order with `caddy adapt --pretty` if the owner runs it.

## Non-goals

The gate itself, `dev/**` (PS-20), the restaurant host, rate limiting at the proxy.

## Tests

None automated. The card lists curl checks for the owner (against the local Docker stack with the default `localhost` / `restaurant.localhost` names): every allowed route answers as before; `POST /api/staff/login`, `GET /api/orders`, `GET /api/orders/stream`, `GET /api/orders/export?month=2026-12`, `PATCH /api/orders/x`, `POST /api/menu`, `PATCH /api/menu/x`, `POST /api/orders/x/confirm-payment`, `POST /api/orders/x/staff-switch-to-cash` answer **404 on the customer host** and work as before on the restaurant host.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The two Caddyfiles have the same allow-list; the restaurant block is unchanged | `code-reviewer`, `security-reviewer` (reviews) |
| `make check` still green | `make check` exit 0 (gate) |
| The curl list above on the Docker stack, and the customer app works fully (menu, order, payment pages, live updates, QR download) | owner acceptance, "unverified" until done |
| `caddy validate` / `caddy adapt` accept both files | owner acceptance (agents don't run Caddy), "unverified" until done |
