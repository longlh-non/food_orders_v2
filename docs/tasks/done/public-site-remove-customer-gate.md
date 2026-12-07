---
executor: task-executor
scopes: [dev-infra]
workKinds: [infra]
blockedBy: [public-site-contract, menu-db3-backend-pricing, order-key-backend, staff-orders-feed-backend, order-abuse-limits-backend, order-privacy-shared-client, order-privacy-customer-state, order-privacy-customer-pages, public-site-customer-cart-errors, order-privacy-restaurant-feed, order-abuse-limits-deploy-config, public-site-customer-api-allowlist]
securityReview: required
---

# Proxy: remove the shared website password from the customer site only (last)

Planned 2026-12-04. **Owner decision 2026-12-04: safety first, the gate comes off last.** This card is blocked by every safety card of this work (listed in `blockedBy`, all must be in `docs/tasks/done/` with passed reviews). If the owner answered **no** to PS-17, remove `public-site-customer-api-allowlist` from `blockedBy` and quote the owner's answer here before starting. Security review required: this changes who can reach the backend from the internet.

## Sources

`deploy/Caddyfile` (the `(demo_gate)` snippet, the long ACCESS GATE and CROSS-SITE comments, `customer.example.com` block), `deploy/docker/Caddyfile` (`(demo_gate)`, `{$CUSTOMER_HOST:localhost}` block; kept in sync by hand), `deploy/docker/compose.yaml` (comments about the gate), `deploy/docker/caddy.env.example`, decisions PS-17 and PS-18.

## Goal

1. Remove `import demo_gate` from the **customer** host block in **both** Caddyfiles. Keep it on the restaurant host (PS-18). Keep the `(demo_gate)` snippet (the restaurant uses it), the cross-site 403, the 64 KB body limit, `header_up -Authorization` (harmless, keeps the rule "the backend never reads `Authorization`") and the security headers.
2. Update the comments in both Caddyfiles, `compose.yaml` and `caddy.env.example` that say the gate covers both sites or "everything they serve", so they say: the gate covers the restaurant host only; the customer host is public, protected by the backend (keys, staff session, MENU-DB3, rate limit, static cap) and the allow-list. The CROSS-SITE note keeps its reason (it still protects the restaurant host's cached credentials, and on the customer host it stops a hostile page from posting orders from a visitor's browser).
3. Nothing else changes: no new directive, no `trusted_proxies`, no new module.

## Release (for the owner; agents don't deploy)

Deploy only after **everything** of this work, including `public-site-docs`, is accepted: backup, new backend (step 13), both web builds, check the restaurant login and the customer flow **with the gate still on**, and only then the new Caddyfile (`sudo systemctl reload caddy`, or recreate the Docker `caddy` service). Rolling back the gate = putting `import demo_gate` back and reloading Caddy; no data changes.

## Non-goals

Docs prose (`public-site-docs`), the restaurant gate, HSTS, upgrading Caddy.

## Tests

None automated. Owner curl checks (listed in the card's review): `curl -sI https://<customer host>/` is **200 without** a password; `curl -sI https://<restaurant host>/` is still **401**; the allow-list 404s of `public-site-customer-api-allowlist` still hold; a cross-site `POST /api/orders` (header `Sec-Fetch-Site: cross-site`) is 403.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Only the customer blocks lost the gate, in both files, identically; restaurant unchanged; comments true | `code-reviewer`, `security-reviewer` (reviews) |
| `make check` still green | `make check` exit 0 (gate) |
| The curl checks above on the real host and on the local Docker stack; the customer app works end to end on a phone without any password prompt | owner acceptance, "unverified" until done |
