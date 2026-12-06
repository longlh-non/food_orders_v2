---
executor: task-executor
scopes: [dev-infra, docs]
workKinds: [infra, documentation]
blockedBy: []
securityReview: required
---

# Dev mDNS unit: stop running a user-writable script as root, and remove the home path

Planned 2026-12-06 from the security review of `design-doc-system-overview` (`docs/reviews/security-design-doc-system-overview.md`, "Separate finding") and the code review of the same card. **Editing `dev/**` and `.claude/skills/local-ops/SKILL.md` needs the owner's explicit approval for this task** (Safety policy). Without it, stop and ask. Agents never run `sudo`: they print the commands for the owner.

## Why

`dev/food-orders-mdns@.service` (tracked) is the systemd template that publishes `customer.local` and `restaurant.local` to phones. Three problems, all read from the file on 2026-12-05:

1. **Root runs a script the user can edit.** The unit has no `User=`, and the local-ops skill installs it with `sudo cp ... /etc/systemd/system/` and `sudo systemctl enable --now`. So `avahi-publish` runs as **root at every boot**, started by a script in the owner's home folder. Anything that runs as the owner (a build hook, a package script, an agent working under the "never run sudo" rule) can edit that script and get root at the next start or restart, without `sudo`. On a laptop where the owner is already an administrator this adds little for the human, but it breaks the boundary that agents never get root.
2. **The tracked file contains a home path with the local login name:**
   `ExecStart=/home/<login>/flutter_projects/food_orders/dev/mdns-publish.sh %i`.
   The login name looks like an institutional or employee ID. If the repo is pushed anywhere, it is published and stays in git history. It is not a credential, so the risk is low, but it is personal information that has no reason to be in the repo.
3. **It points at another checkout** (`food_orders`, not `food_orders_v2`). Installed from this repo, root runs a file this repo's reviews never see, or the unit fails if that folder is gone.

What the unit does is small: it runs `dev/mdns-publish.sh <name>`, which reads the first non-Docker IPv4 address with `ip -4 -o addr show scope global` and runs `exec avahi-publish -a -R <name> <ip>`. `avahi-publish` only talks to `avahi-daemon` over D-Bus; it needs no root and reads no secret.

## Goal

After this card, nothing a normal user can edit is run as root, the tracked files hold no personal path, and the install steps in the docs match.

1. **The script runs from a root-owned system path.** `dev/mdns-publish.sh` stays in the repo as the source. The documented install copies it to `/usr/local/lib/food-orders/mdns-publish.sh`, owned by `root:root`, mode `755`, in a root-owned folder (mode `755`). The unit's `ExecStart=` names that fixed path. No `/home/...` path anywhere in `dev/`.
2. **The service does not run as root, if avahi allows it.** Try `DynamicUser=yes` first (the stock Avahi D-Bus policy lets any user publish; **unverified, the owner checks it**). Add the cheap hardening that fits a one-line publisher, each only if it does not break publishing: `NoNewPrivileges=yes`, `ProtectHome=yes`, `ProtectSystem=strict`, `PrivateTmp=yes`, `ProtectKernelTunables=yes`, `RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK` (the script needs `ip`, which talks netlink), `CapabilityBoundingSet=` (empty). If `DynamicUser=yes` makes avahi refuse the publish, the fallback is to keep root but keep **all** the hardening options above, and say so in the card's notes. Either way rule 1 holds, so a user-writable file is never run as root.
3. **Keep the behaviour:** one instance per alias (`food-orders-mdns@customer.local`), `Requires=avahi-daemon.service`, `Restart=on-failure`, the "restart after changing wifi" gotcha, the IP selection in the script. Do not change which address is published; that is a separate question.
4. **Docs** (the install and update steps only):
   - `.claude/skills/local-ops/SKILL.md` lines about installing the unit (around 148-176): the new install lines with `sudo install -d -m 755 -o root -g root /usr/local/lib/food-orders`, `sudo install -m 755 -o root -g root dev/mdns-publish.sh /usr/local/lib/food-orders/mdns-publish.sh`, `sudo cp dev/food-orders-mdns@.service /etc/systemd/system/`, `sudo systemctl daemon-reload`, then `enable --now` for both aliases. Say plainly that **after changing `dev/mdns-publish.sh` the owner copies it again**, because the service no longer reads the repo copy (the price of the safer layout).
   - `docs/runbook-local.md` section 2 and the table row for `dev/mdns-publish.sh` and the unit (lines about 71, 631, 714): the same, and a short "migrating an old install" note: stop and disable the old instances, `sudo cp` the new unit over `/etc/systemd/system/food-orders-mdns@.service`, `sudo systemctl daemon-reload`, restart.
   - `docs/design/01-system-overview.md` mentions the unit in the local-dev topology: update that one passage to the new path rule (the design doc may be edited by this card for that passage only).
   - Printed commands only; no agent runs them.

## Non-goals

- Rewriting git history to remove the old path. The owner decides that separately, and only if the repo will ever be public. Say so in the review; do not do it.
- Changing which IP is published, adding IPv6, or changing the `.local` names.
- The Caddy/nginx dev configs, `dev/Caddyfile`, `dev/nginx.conf`, the deployed server units (`deploy/`).
- Any code outside `dev/` and the three docs above.

## Tests and checks

No automated test exists for systemd units. Checks the executor can run **without sudo**:

- `bash -n dev/mdns-publish.sh` (exit 0) and `shellcheck` if installed (record "not installed" otherwise).
- `systemd-analyze verify dev/food-orders-mdns@.service` (it may warn that the `ExecStart` file does not exist on this machine, because the install step has not been done; record the warnings, and judge them).
- `grep -rn "/home/" dev/ .claude/skills docs/runbook-local.md docs/design` finds no personal path (a path in an explanatory sentence with a placeholder such as `<login>` is fine).
- `make check` exit 0 (nothing in Dart changes).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The unit runs a root-owned script from a fixed system path; no `/home` path in `dev/`; nothing writable by the user is run as root | `security-reviewer` (review) |
| The service is unprivileged (`DynamicUser=yes`) with the hardening that works, or, if avahi refuses, root with the full hardening and a note saying why | `security-reviewer` (review); owner acceptance on the laptop |
| The install and migration steps in the skill, the runbook and the design doc match the new layout and are printed, not run | `code-reviewer` (review) |
| `bash -n`, `systemd-analyze verify`, the `/home/` grep and `make check` are recorded with their exit codes | gates (log files) |
| On the owner's laptop: `systemctl status 'food-orders-mdns@customer.local'` is active, `avahi-resolve -n customer.local` and `restaurant.local` answer, an iPhone on the same wifi opens both names, and `ps -o user= -C avahi-publish` is not `root` (when `DynamicUser=yes` works) | owner acceptance on the real machine, **unverified** until done |
| After editing `dev/mdns-publish.sh` in the repo, the running service still uses the old copy until the owner copies it again (so the safe layout works as intended) | owner acceptance |

## Open decisions (defaults)

| Id | Decision | Default |
|---|---|---|
| MDNS1 | Install folder | `/usr/local/lib/food-orders/` |
| MDNS2 | Run unprivileged | try `DynamicUser=yes`; fall back to root with the full hardening list if avahi refuses |
| MDNS3 | Git history | keep as it is; the old path stays in old commits |
| MDNS4 | Whether the owner wants a one-line helper to copy the script and reload (a `Makefile` target or script) | no; `Makefile` and `tool/**` changes need their own approval |

## Environment limits

Agents can't run `sudo`, start or stop systemd units, or test with a phone. Everything about the running service, avahi's D-Bus policy and the phone is owner acceptance and stays "unverified" until the owner does it.

## Owner approval (2026-12-06)

The owner approved, for this task only: edits to `dev/food-orders-mdns@.service` and `dev/mdns-publish.sh` (`dev/**`), and to `.claude/skills/local-ops/SKILL.md`. Defaults MDNS1 to MDNS4 are accepted as written. The approval does not carry over to any other task. Agents still never run `sudo`; they print the install commands.
