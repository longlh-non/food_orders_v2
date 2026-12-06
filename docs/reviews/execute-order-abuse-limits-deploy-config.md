---
task: order-abuse-limits-deploy-config
status: passed
p0: 0
p1: 0
---

# Review: order-abuse-limits-deploy-config (code-reviewer)

## Changed paths

- `deploy/docker/compose.yaml`: the default network is declared with the subnet `172.30.0.0/24`, and `caddy` gets the fixed address `172.30.0.10`.
- `deploy/docker/backend.env.example`: `TRUSTED_PROXIES=172.30.0.10`, with a comment that it must equal the compose address.
- `deploy/docker/Caddyfile` and `deploy/Caddyfile`: comments only. There is deliberately no `trusted_proxies` setting.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=` or shows its result.

| Command | Exit | Log |
|---|---|---|
| `make check` | 0 | `dcfg-check.log` |
| YAML parse of `compose.yaml` (PyYAML) | 0 | `dcfg-yaml.log` |

`docker compose config` was **not** run. Docker is off limits to agents, so whether Compose accepts the file is unverified.

## Findings: P0 0, P1 0, P2 3

- **P2-1:** Docker could in principle give another service the address `.10`. Docker allocates from `.2` upwards, so it is practically impossible, and a clash would stop `caddy` from starting, which fails closed. An optional `ip_range` on the network could reserve `.10`. **Accepted.**
- **P2-2:** the startup line `trusted proxies: 1` only proves that the value parsed, not that it matches Caddy's real address. The two-phone check is the real test. **Owner check.**
- **P2-3:** the real client address reaching Caddy depends on Docker's published-port handling, especially for IPv6. **Owner check.**

## Checked and found clean

- The compose address and `TRUSTED_PROXIES` are the same single IP, and a single IPv4 address is a valid value.
- The `ipam` subnet that a fixed `ipv4_address` needs is declared correctly. `backend` and `backup` (`network_mode: none`) are unaffected.
- No new port is published. The backend still has no `ports:`. Neither Caddyfile has `trusted_proxies`.
- The comments match `backend/lib/client_address.dart`.
- The `systemd` comment is right: Caddy reaches the backend over loopback there, which the default already trusts.

## Owner checks (unverified)

- `docker compose -f deploy/docker/compose.yaml config` accepts the file.
- The startup line shows `trusted proxies: 1` with no "invalid" or "untrusted peer" line.
- Two phones on different networks get separate limits.
- The range doesn't collide with another network or VPN. If it does, change the subnet, the Caddy address and `TRUSTED_PROXIES` together.
