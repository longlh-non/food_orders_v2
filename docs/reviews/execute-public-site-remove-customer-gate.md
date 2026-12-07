---
task: public-site-remove-customer-gate
status: passed
p0: 0
p1: 0
---

# Review: public-site-remove-customer-gate (code-reviewer)

Security review: `docs/reviews/security-public-site-remove-customer-gate.md`.

## Changed paths

- `deploy/Caddyfile` (systemd path) and `deploy/docker/Caddyfile` (Docker path): `import demo_gate` removed from the **customer** host block only. The `(demo_gate)` snippet and the restaurant block's `import demo_gate` are unchanged. The cross-site 403, the 64 KB limit, the allow-list `route`, `header_up -Authorization` and the security headers are unchanged. No new directive, no `trusted_proxies`.
- In place of the removed line, a comment says the omission is on purpose (PS-17), gives the rollback (put the line back; reload Caddy, or recreate the Docker `caddy` service) and says **not to deploy before the new backend (schema step 13) and both new web builds are live**.
- Comments corrected in both Caddyfiles, `deploy/docker/compose.yaml` and `deploy/docker/caddy.env.example`: the gate covers the restaurant host only; the customer host is public, protected by the backend (order keys, staff session, server-side pricing, rate limit, unpaid static cap) and the allow-list. The cross-site note states its reason for both hosts and now says that browsers without `Sec-Fetch-Site` and `same-site` requests are not stopped on the customer host. An unset gate hash is noted as also stopping the customer host (one file). `FOOD_ORDERS_AUTH_*` names are kept.

`import demo_gate` remains only at `deploy/Caddyfile:201` and `deploy/docker/Caddyfile:144` (restaurant blocks) and in the snippet definitions. Braces balance: 20/20 and 22/22.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make check` (executor, before a last comment wrap) | 0 | `gate-check.log` |
| `make check` (final, after the review comment fixes) | 0 | `gate-final-check.log` |

`make check` doesn't touch these files. **Nobody ran Caddy**: `caddy validate` and `caddy adapt --pretty` are the owner's.

## Findings: P0 0, P1 0, P2 4 (all fixed, comment text only)

- The setup check said `curl -sI https://<host>/` (expect 401); true only for the restaurant host. **Fixed.**
- "An unset hash makes Caddy refuse to load the file" did not say that this also stops the public customer host. **Fixed** in both files.
- The customer-host comment "restaurant gate credentials are stripped" was odd with no gate there. **Fixed:** "any such header is dropped here".
- "Share the password with the demo viewers" now reaches only restaurant viewers. Left: harmless and still true.

The security reviewer's two comment findings (release order; old browsers and the cross-site wording) are fixed too.

## Decisions made during the work

- **A short comment where the line was removed,** so a later reader knows the omission is on purpose, with the rollback. The card didn't ask for it.
- **The `header_up -Authorization` comments reworded** (the directive is unchanged, as the card says).
- **`FOOD_ORDERS_AUTH_*` not renamed:** a rename would break deployed env files; this card is comments and one line.
- **`HOST3`, `docs/ci-cd-decisions.md` and the "demo viewers" wording left as they are:** they still describe the restaurant gate truthfully.
- **The release-order warning put in the Caddyfiles themselves** (security review), not only in the card.

## Unverified

- `caddy validate` and `caddy adapt --pretty` on both files.
- The curl checks (listed in the `public-site-docs` card): customer 200 without a password, restaurant 401, the staff routes 404 on the customer host, a cross-site POST 403.
- That a customer phone orders and follows its order with no password prompt; the real client address seen by the backend behind Docker.
