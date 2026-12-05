---
task: design-doc-system-overview
status: passed
p0: 0
p1: 0
---

# Review: design-doc-system-overview (code-reviewer)

## Changed paths

- `docs/design/README.md` (new)
- `docs/design/01-system-overview.md` (new)
- The card: its "Owner answers (2026-12-05)" section records DD-1 to DD-4 as the defaults.

## Gates

`scratchpad` is `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make format-check` | 0 | `scratchpad/dd1-format-check.log` |
| `make check` | 0 | `scratchpad/dd1-check.log`: 0 analyzer infos, not the 37 the card expected; they were fixed by `gates-green-material-deprecation` |
| `make format-check` (after the fixes) | 0 | `scratchpad/dd1-r1-format-check.log` |
| `make check` (final) | 0 | `scratchpad/dd1-final-check.log` |
| `grep -nP '\t' docs/design/*.md` | 1 (no tabs) | `scratchpad/dd1-tabs.log` |
| width of the diagram lines | widest is 96 | checked by awk in this session |

## Round 1: P0 0, P1 1, P2 4 (all fixed)

- **P1-1:** the SSE diagram drew the `/my-orders/stream` → client → customer banner path as working today. **Fixed:** that branch is marked [Planned], and a "TODAY" line explains the 401/403 answer and the 2 s retry.
- **P2-1:** the reconnect wording. **Fixed:** an error waits 2 s; a clean end of the stream reconnects at once.
- **P2-2:** "401" needed "or 403 when staff routes are disabled". **Fixed** in the diagram and in section 7.
- **P2-3:** the dev Caddy `flush_interval` line, and the env file "loaded by a systemd drop-in". **Fixed.**
- **P2-4:** the `make check` result differs from the card's expectation: exit 0 with 0 infos, not 37. Recorded above.

## Re-review 1: P0 0, P1 0, P2 2

- **P2-A and P2-B:** two prose lines were over the file's ~100-column wrap. **Fixed** by reflowing them.
- One original prose line, line 190, is 102 columns. **Accepted** as cosmetic.

## Follow-ups found elsewhere (not this card)

- `docs/deploy.md` section 11 still says `GET /orders` and the stream are open, and that client prices are trusted. → `public-site-docs` (already in its sources).
- The "EventSource" comment in `deploy/Caddyfile`. → `public-site-customer-api-allowlist`, which edits both Caddyfiles.
- The runbook's stale "Mobile access" pointer, and `TRUSTED_PROXIES` missing from the runbook's settings table. → `public-site-docs` and `order-abuse-limits-deploy-config`.
- The split view on `:8082` probably can't reach `/api`. **Unverified.** It can be documented in the local-ops skill or `order-privacy-customer-pages`, or fixed with a dev host (a `dev/**` change, which needs owner approval).
- `dev/food-orders-mdns@.service` hard-codes a home path that contains the local user name, points at another checkout, and runs as root. See the security report. It needs its own card, with owner approval for `dev/**`.

## Unverified

How the diagrams render on GitHub, in an editor and in a terminal. This is owner acceptance.
