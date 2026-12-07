---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [public-site-remove-customer-gate]
securityReview: required
---

# Docs: the public customer site (CLAUDE.md risks, `docs/deploy.md`, runbook)

**`CLAUDE.md` wins if this card and `CLAUDE.md` ever disagree.** (Updated in review round 2 of `public-site-contract`, 2026-12-04: the customer key's weak points.)

Planned 2026-12-04. **Editing `CLAUDE.md` needs the owner's explicit approval for this task** (Safety policy); without it, do the other files and stop before `CLAUDE.md`. Never runs at the same time as another card that edits `CLAUDE.md`, `docs/deploy.md` or `docs/runbook-local.md` (today also `status-finished-docs`, `staff-login-docs`, `qr-static-docs`, `auto-commit-docs-runbook`). Security review required: it states the security posture and the accepted risks.

## Branch conflict (read first)

`docs/runbook-local.md` and `docs/deploy.md` have newer versions on the unmerged branch `docs/release-deploy-docs` (local and `origin`). The planner could not read it (no shell in planning). Before editing, the executor runs (read-only) `git log --oneline main..docs/release-deploy-docs`, `git diff main...docs/release-deploy-docs -- docs/deploy.md docs/runbook-local.md` and `git show docs/release-deploy-docs:docs/deploy.md`, and reports which sections both touch (expected overlap: the gate section 5.6, Docker 11a, the DigitalOcean checklist 11b.2 / 11b.3 with the "401 without the gate password" checks, Known risks 11, Acceptance status 12, the release procedure). **PS-21 (owner): merge that branch first (recommended), then edit on top.** If the owner says otherwise, the executor stops and asks; it never merges, rebases or resolves a conflict without the owner asking in this task.

## Sources

CLAUDE.md as left by `public-site-contract` (the "Contract ahead of code" note, "Payment expiry and the payment routes" accepted-risk bullet, "Staff ID and password" weak points, "Known limitations"), `docs/deploy.md` (2. gate secrets, 5.6 gate, 5.9, 7, 8, 11, 11a, 11b, 12), `docs/runbook-local.md`, the final Caddyfiles and `compose.yaml`, the decisions table in `public-site-contract` with the owner's answers.

## Goal

1. **CLAUDE.md** (with approval):
   - Remove the shipped items from the "Contract ahead of code" note (keep the note if other planned items remain).
   - Rewrite the accepted risks that change: customer routes now need the order key (the "anyone who knows an order id can switch all unpaid orders to cash" risk is gone; what remains: whoever holds a key, e.g. a shared phone); `GET /orders` and the stream are no longer open (remove "Customer names and orders are readable by anyone ..."); "Prices are trusted from the client" is gone (MENU-DB3 shipped); "Static orders never expire and are never rate-limited" becomes "rate-limited per client address, capped (PS-15), still never expire".
   - New Known limitations, stated plainly: the customer site is **public on the internet**; per-address limits are shared by everyone on one network (the shop's wifi, a carrier NAT) and are lost at restart; a customer who clears storage or changes phone loses sight of their orders (PS-9); orders placed before step 13 can't be paid or switched by the customer (PS-7); the restaurant site still relies on the shared gate plus the shared staff login (PS-18); the order id is still chosen by the client; `fetch` streaming on iOS is owner-verified or "unverified".
   - **The customer key's weak points** (handed over from `public-site-contract`, code review P2-6 / N-8), stated plainly in "Customer order key" and "Known limitations": the key sits in the customer origin's `localStorage` with no `Content-Security-Policy` (like the staff token), so a script injected into the customer page could read it and act on that customer's orders; and a lost `POST /orders` reply (the network drops after the server stored the order) loses the key, so that customer never sees the order, and a retry with the same order id gets 409 ("already exists"), not the key; the customer asks staff.
   - Layout / Code pointers: the new backend files (client address, limiter), `lib/customer/state/order_key_storage*.dart`, `MyOrders`' new role, `OrderRepository` being restaurant/demo only.
2. **`docs/deploy.md`:** the gate covers the restaurant host only (2, 5.6, 11b.2 row 4 and the `curl -sI` checks: customer 200, restaurant 401); the allow-list (if PS-17); `TRUSTED_PROXIES` in `backend.env` (Docker) and why it must match `compose.yaml`; the release order from `public-site-remove-customer-gate` (gate off last, after checking with the gate still on); 11 Known risks; 12 Acceptance status rows (customer site without password, per-client limit with two phones, allow-list 404s) as **unverified**. Fix the stale wording "the EventSource to /api/*" (the apps use `fetch` streaming).
3. **`docs/runbook-local.md`:** what changes for the owner day to day: a customer's orders stay on their phone across reloads; staff must be signed in to see orders; reload every tablet after the update; the new 429 / "transfer busy" messages and what to tell customers; how to read the step 13 note before updating.

## Non-goals

Any code or config; translating the docs; the l10n README beyond what changed.

## Tests

None (docs). Check every statement against the code and config as merged.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The branch overlap was checked and handled as the owner decided (PS-21) | review of the executor's report; owner acceptance |
| No doc still says the customer site is behind the password, or that orders / prices are open / trusted | `code-reviewer`, `security-reviewer` (reviews) |
| Every unverifiable item says "unverified" | `code-reviewer` (review) |
| Only the three docs files (and CLAUDE.md, if approved) changed | `git diff --stat` in the review |
| `make check` green | `make check` exit 0 (gate) |

## Follow-ups from the `order-abuse-limits-deploy-config` review (2026-12-06)

- **`TRUSTED_PROXIES` on systemd:** say that the systemd `backend.env` must leave `TRUSTED_PROXIES` out, or set it to `127.0.0.1,::1`. The value `172.30.0.10` is for the Docker stack only. Copying it to systemd would make every customer share one rate-limit bucket.
- **Docker and IPv6:** document the owner check (what address Caddy logs for an IPv6 or cellular phone) and the two options if every IPv6 customer shows up as `172.30.0.1`: publish no AAAA record, or enable `ip6tables` in the Docker daemon.
- **The owner's server checklist** after deploying: `docker compose config`; the startup line `trusted proxies: 1`; `docker network inspect food-orders_default`; two phones on different networks; `docker compose ps` publishes only 80 and 443.

## Owner approval (2026-12-06)

The owner approved the `CLAUDE.md` edit for this task ("CLAUDE.md approval for step 14: yes"). The approval covers only the changes this card describes, including the deferred follow-ups listed in the sections above and in the reviews (for example the 400 answer for a slow body, the Known-limitations sentence about a stalled body, the `TRUSTED_PROXIES` formats, the `CLAUDE.md` line that names `streamMyOrders`, removing the "Contract ahead of code" note once everything has shipped). It does not carry over to any other task.

## Follow-up from the `order-privacy-customer-state` review (2026-12-06)

- **Known limitations:** add one line: a 200 reply to `GET /my-orders` that omits an order id deletes that key for good, so a hostile server or an injected `[]` (plain HTTP, a captive portal) can wipe the customer's stored list. The key stays valid on the server and nothing is exposed; the customer loses the tracking of that order. Also say that the 24 h forgetting rule uses the customer's own clock.

## Follow-ups from the `public-site-remove-customer-gate` reviews (2026-12-07)

- **Docs that still say the gate covers both hosts:** `docs/deploy.md` and similar prose. Update them before release (security review note).
- **The release checklist must state the order:** dated backup, new backend (schema step 13), both web builds, check the restaurant login and the customer flow with the gate still on, and only then the new Caddyfile. Deploying the Caddyfile alone with an old backend opens `POST /orders` to the internet with client prices, no keys and no limits.
- **Known limitations to add:**
  - the cross-site guard refuses only `Sec-Fetch-Site: cross-site`: `same-site` requests pass, and browsers that send no such header (for example Safari before 16.4) are not stopped, so a hostile page can still post cash orders from such a visitor's browser (it only uses up that visitor's order limit; no credentials are involved);
  - Caddy 2.6.2 has no default read-header timeout, so a slow-connection attack now works against the public customer host. A `servers { timeouts }` block is a new directive and its own card.
- **Owner checks after deploy:** from two real addresses, confirm the backend logs different client addresses (if Docker's userland proxy hides them, every customer shares one 20-order bucket); `curl -sI https://<customer>/` 200 without a password; `curl -sI https://<restaurant>/` 401; the staff routes 404 on the customer host (`POST /api/staff/login`, `GET /api/orders`, `GET /api/orders/stream`, `PATCH /api/orders/x`); a cross-site POST (`Sec-Fetch-Site: cross-site`) 403 on both hosts (send credentials on the restaurant host, else 401 comes first); `curl -sI http://<customer>/` redirects 308 to https; an unknown Host header serves nothing; a customer route on the restaurant host without credentials is 401.
- **The unset-hash case:** with the restaurant gate hash unset Caddy refuses to load the file, which also stops the public customer host (one file). Say so in the deploy docs.
