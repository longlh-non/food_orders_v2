---
task: public-site-docs
status: passed
p0: 0
p1: 0
---

# Review: public-site-docs (code-reviewer)

Security review: `docs/reviews/security-public-site-docs.md`. The owner approved the `CLAUDE.md` edit for this card on 2026-12-06 (the changes the card describes and its deferred follow-ups only).

## Changed paths

- `CLAUDE.md`:
  - The "contract ahead of code" note is replaced by a short "shipped" note.
  - The Caddy paragraph now describes the deployed state: the customer host has no password and an allow-list, the restaurant host keeps the password; it says plainly that **nobody has run Caddy on these files**.
  - The `POST /orders` row has the 400 for a body that does not arrive within 10 seconds.
  - `TRUSTED_PROXIES` formats, the line naming `streamMyOrders`, a "Weak points of the key" bullet, the 24 h rule counted from `placedAt`, new Known limitations (public site, per-address limits shared per network, orders from before step 13, stream-slot exhaustion, the partial cross-site guard, no Caddy read-header timeout, only `POST /orders` rate-limited), the Code pointers.
- `docs/deploy.md`: the gate covers the restaurant host only; the new release order (7.3 and 11a.6: dated backup, new backend, both web builds, check with the old Caddyfile live, new Caddyfile last, with validate); `TRUSTED_PROXIES` for systemd and Docker; section 8 checks 14 to 19; section 11 rewritten; section 12 rows, all unverified.
- `docs/runbook-local.md`: new section 4f for the owner's day to day (customers' orders stay on the phone, the three customer messages, staff sign-in, fake orders and the emergency stop), the `TRUSTED_PROXIES` row, steps 9 to 13.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make check` (executor) | 0 | `docs14-check.log` |
| `make check` (after fix round 1 and the re-review fixes; backend +1166) | 0 | `docs14-final-check.log`, `docs14-final2-check.log` |

`make check` does not read docs.

## Findings

**Code review: P0 0, P1 0, P2 4 (all fixed or recorded).**
- The runbook described the 24 h rule wrongly (the banner never lists ended orders; the rule drops the stored key, counted from `placedAt`). **Fixed** in the runbook and the CLAUDE.md "In the browser" bullet.
- The runbook did not quote the shorter menu-changed text. **Fixed.**
- Check 19 omitted the chime and the ceiling slots. **Fixed.**
- The stream-slot limitation was imprecise ("until a backend restart"; 67 orders need more than one 10-minute window). **Fixed.**

**Security review round 1: P0 0, P1 1, P2 4.**
- **P1 (fixed):** CLAUDE.md said the allow-list was "checked locally with `caddy adapt` and a stand-in backend". Nobody ran Caddy on the shipped files (both earlier execute reviews say so). The sentence now says so, `docs/deploy.md` limits the old local test to the file before the allow-list, and 7.3 step 5 and 11a.6 step 5 include `caddy validate` before the reload.
- P2 Docker release order (the whole source rsync would put the new Caddyfile on the server early): **fixed**, see below.
- P2 check 19 harms production if run carelessly: **fixed** (off-hours, tell staff, chime, 21 of 60 slots).
- P2 no fake-order response plan in the runbook: **fixed** (cancel them; emergency stop by putting the password back on the customer host, with the Docker note).
- P2 unthrottled public GET routes not recorded: **fixed** (new Known-limitations line in CLAUDE.md and `docs/deploy.md`).

**Security re-review: P0 0, P1 0, P2 3 (all fixed).** The P1 is gone. Two mistakes in the new Docker step, which the author wrote:
- the rsync exclude pattern `deploy/docker/Caddyfile` would not match, since the source is `deploy/` and patterns are relative to it. Now `--exclude docker/Caddyfile`, with a command to send the file alone (root-owned) in step 5;
- the one-off `docker run ... -e FOOD_ORDERS_AUTH_*` validate command would pass nothing (the values live in `caddy.env`, read by compose) and fail falsely. Now validated with the compose service: `docker compose run --rm --no-deps --entrypoint caddy caddy validate ...`;
- the runbook's emergency stop pointed only at the systemd section: now also 11a.6, with the note that a hand-edited server copy is overwritten by the next rsync.
Also fixed: the version note in `docs/deploy.md` ("`deploy/Caddyfile` was checked on Caddy 2.6.2") now says it predates the allow-list. Not changed: the same wording in a comment of `deploy/docker/Caddyfile` (a config file, outside this card).

## Decisions made during the work

- The stream-slot exhaustion is documented as a limitation, not a code change (the code counts ended orders too).
- The "Customer names and orders are readable ..." line kept as it was (already correct); lines were added around it.
- The key-loss limitation says a retry with the same id gets 409 (a new tap makes a new id).
- The Docker network name is not stated as fact; a `docker network ls` fallback is given and marked unverified.
- The two-address check is by effect (21 orders from one address), because the backend never logs an address.
- No line was added to `docs/decisions.md`: the CLAUDE.md approval is already recorded there and the executor invented no decisions.
- The Docker step 5 validate command was changed from a one-off `docker run` to the compose service after the re-review, because env values from `caddy.env` don't reach a plain `docker run`.

## Unverified

- Everything about Caddy: `caddy validate` and `caddy adapt` on both files, the allow-list 404s, the cross-site 403, the restaurant 401, the 308 redirect, the unknown Host.
- The new Docker validate command and the whole release procedure.
- Real browsers (iOS Safari streaming with the key header) and the real client address behind Docker for IPv6 and cellular customers.
