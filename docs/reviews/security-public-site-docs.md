---
task: public-site-docs
status: passed
p0: 0
p1: 0
---

# Security review: public-site-docs

Gates and the full list of changes: `docs/reviews/execute-public-site-docs.md`. This is documentation that states the security posture of the public customer site, so the risk is a wrong or overstated statement, or an instruction that would make the owner deploy unsafely. Nothing was run.

## Round 1: P0 0, P1 1, P2 4

- **P1 (fixed):** CLAUDE.md claimed the allow-list was checked with `caddy adapt`; nobody had run Caddy on the shipped files. An owner who read it might skip `caddy validate` before the first public reload. Corrected in `CLAUDE.md` and `docs/deploy.md`; `caddy validate` added to the release steps.
- **P2 (fixed):** the Docker release order let the new Caddyfile reach the server early (the source rsync copies it, and Caddy mounts the file).
- **P2 (fixed):** the two-address check places 21 real orders, which ring the kitchen chime and use 21 of the shop's 60 ceiling slots.
- **P2 (fixed):** the runbook had no response plan for fake orders.
- **P2 (fixed):** the unthrottled public routes were not listed in the known limitations.

## Re-review: P0 0, P1 0, P2 3 (fixed)

The P1 is gone: no sentence in the three files implies Caddy was run on the current Caddyfiles. The new Docker step had two mistakes that could cause a wrong action at release time: the rsync exclude pattern did not match (the Caddyfile would be sent early) and the validate command would fail falsely (the gate values are in `caddy.env`). Both fixed; the emergency stop now names the Docker path. No new secret, personal detail or home path.

## Confirmed accurate (against code, Caddyfiles and the earlier reviews)

The accepted risks and known limitations: the customer key in `localStorage` with no Content-Security-Policy, a lost reply losing the key, the `[]` wipe, the 24 h rule on the customer's clock, the cheap global ordering outage, a flood filling the store, stream-slot exhaustion, the partial cross-site guard, no Caddy read-header timeout, shared per-address limits and the IPv6 and Docker address question, orders from before step 13 having no key, the restaurant gate plus one shared staff login. `TRUSTED_PROXIES` guidance matches `client_address.dart` and fails toward one shared bucket. The systemd release order is safe, and the rollback rule (never roll the backend back while the customer host has no password) is right. No `CLAUDE.md` edit weakens a rule or removes a warning.

## Unverified

Caddy parse, adapt and behaviour on a real host; whether Docker keeps the real client address; the new Docker validate command; real browsers and phones.
