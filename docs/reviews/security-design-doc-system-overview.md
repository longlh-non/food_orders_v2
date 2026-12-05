---
task: design-doc-system-overview
status: passed
p0: 0
p1: 0
---

# Security review: design-doc-system-overview

Gates: see `docs/reviews/execute-design-doc-system-overview.md`.

## Round 1: P0 0, P1 0, P2 3 (all fixed)

- **P2-1:** the consequence of one shared bucket on the Docker path was stated, but not as a blocker. **Fixed:** the doc now says 20 orders per 10 minutes and 5 unpaid transfers shop-wide, and that one device can block everyone. It adds, in bold: do not take real traffic until `order-abuse-limits-deploy-config` ships.
- **P2-2:** calling the systemd images folder "owner-only" overstated the control. **Fixed:** it is owned by the service user `food-orders` (mode 700), and the backend is kept read-only only by `ReadOnlyPaths=`.
- **P2-3:** the local 127.0.0.1 claim had no condition. **Fixed:** "(unless `BIND_ADDRESS` is set)".

Re-review 1: all three are fixed. No new findings.

Checked and found clean:
- no secret value, real host, IP or user name in the doc;
- the exposure rules are stated correctly;
- shipped and planned work are kept apart.

## Separate finding (outside this diff): `dev/food-orders-mdns@.service`

- **Privacy, P2:** `ExecStart` contains an absolute home path that includes the local login name, and the file is tracked by git.
- **Root runs a script the user can edit, P2:** the unit has no `User=`, and the local-ops skill installs it as a root service that starts at boot. The script lives in the user's home folder, so anything running as that user could get root at the next start by editing it, without `sudo`. That weakens the agents' "never run sudo" boundary.
- **Wrong checkout:** the path points at a different folder (`food_orders`, not this repo), so root runs a file this repo's reviews never see.
- **Fix** (needs owner approval, because it is a `dev/**` change): install the script to a root-owned path, or add an unprivileged `User=`, and remove the home path from the tracked file.

## Unverified

- That `ReadOnlyPaths=` really holds on the server.
- The Caddy container's peer address in Docker.
- That port 3000 is closed, checked from outside.
