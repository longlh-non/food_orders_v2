---
task: order-abuse-limits-deploy-config
status: passed
p0: 0
p1: 0
---

# Security review: order-abuse-limits-deploy-config

Gates: see `docs/reviews/execute-order-abuse-limits-deploy-config.md`.

## Result: P0 0, P1 0, P2 2

- **A client can't forge its address.** The backend takes the rightmost `X-Forwarded-For` entry, and only from the exact trusted address. Everything a client sends sits to the left of the entry Caddy adds. Whether Caddy 2.6.2 overwrites or appends doesn't matter for this. The card's "verify Caddy sets it" item can be closed.
- **Fail-safe.** A missing or invalid value falls back to the default. A wrong but valid address makes every customer share one bucket, and never grants trust to a client.
- **Staff routes are unaffected.** The staff gate and its lock never use the client address.
- **Other containers can't claim the address.** Only `backend` and `caddy` are on the network. `backup` has no network, and the containers drop all capabilities, so none can spoof an address.
- **Exposure is unchanged.** Only 80 and 443 are published, and the backend has no `ports:`.

## Deferred

- **P2-1:** copying `TRUSTED_PROXIES=172.30.0.10` into a systemd deployment would collapse the limits into one bucket, because there Caddy reaches the backend from `127.0.0.1`. The comment in `backend.env.example` covers it. **Deferred to `public-site-docs`:** one sentence saying the systemd env file must leave `TRUSTED_PROXIES` out, or set it to `127.0.0.1,::1`.
- **P2-2:** IPv6 clients may all arrive at Caddy as the bridge gateway (`172.30.0.1`), because Docker's userland proxy hides their real address. Then every IPv6 customer shares one bucket, and an IPv6 attacker could use it up. This change doesn't cause or worsen that. The global ceiling is the only protection for that family. **Owner check**, with two options if confirmed: publish no AAAA record, or enable `ip6tables` in the Docker daemon.

## Owner checks (unverified)

1. After `up`, the backend log shows `trusted proxies: 1` and no "invalid" line.
2. `docker network inspect food-orders_default` shows subnet `172.30.0.0/24` with Caddy at `.10`.
3. Two phones on different networks don't limit each other, and no "untrusted peer" line appears.
4. From an IPv6 or cellular phone, see what address Caddy logs as the client. If it is `172.30.0.1`, see P2-2.
5. `docker compose ps` shows only `0.0.0.0:80` and `0.0.0.0:443` published.
