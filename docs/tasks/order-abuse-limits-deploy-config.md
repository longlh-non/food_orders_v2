---
executor: task-executor
scopes: [dev-infra]
workKinds: [infra]
blockedBy: [order-abuse-limits-backend]
securityReview: required
---

# Deploy config: let the backend trust Caddy's `X-Forwarded-For` (Docker and systemd)

Planned 2026-12-04. Decision PS-12 in `public-site-contract`. Without this, in the Docker stack the backend sees every customer as Caddy's container address and the per-client limit of `order-abuse-limits-backend` becomes **one shared limit for the whole shop** (it fails safe, but would refuse real customers). `deploy/**` edits don't need the per-task approval list, but they change network behaviour, so security review is required. **No `dev/**` change** (the dev proxies talk to the backend on `127.0.0.1`, which is the default trusted address).

## Sources

`deploy/docker/compose.yaml` (the default compose network; `caddy` and `backend` services; `backup` has `network_mode: none`), `deploy/docker/backend.env.example`, `deploy/docker/Caddyfile`, `deploy/Caddyfile` (systemd: Caddy reaches `localhost:3000`, so the default works), the Docker sections of `docs/deploy.md` (read only; the text is `public-site-docs`), Caddy 2.6.2 `reverse_proxy` header behaviour (it sets `X-Forwarded-For` to the client address for requests from untrusted clients; **verify, don't assume**).

## Goal

1. `compose.yaml`: give the default network a fixed subnet and the `caddy` service a fixed address on it (e.g. `172.30.0.0/24` and `172.30.0.10`; pick a private range and say why in a comment). Nothing is published besides 80/443; the backend still has no `ports:`.
2. `backend.env.example`: `TRUSTED_PROXIES=<the caddy address>` with a comment ("not secret; must match compose.yaml").
3. Both Caddyfiles: **no** `trusted_proxies` setting (Caddy must not trust anything a client sends); add a one-line comment near `reverse_proxy` that the backend reads the rightmost `X-Forwarded-For`.
4. A short comment in `compose.yaml` explaining what goes wrong if the two values drift (one shared bucket; the backend prints its "untrusted peer" line).

## Non-goals

Docs prose (`public-site-docs`), the gate, the allow-list, `dev/**`, a Caddy rate-limit module.

## Tests

No automated test exists for these files. The executor runs `docker compose -f deploy/docker/compose.yaml config` **only if the owner allows it in this task** (it reads the env files' paths); otherwise the check is the review.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The two values match; nothing else in the stack changed; no port published | `code-reviewer`, `security-reviewer` (reviews) |
| `make check` still green | `make check` exit 0 (gate) |
| With the stack running, two phones on different networks get separate limits, and the backend prints no "untrusted peer" line | owner acceptance, "unverified" until done |
