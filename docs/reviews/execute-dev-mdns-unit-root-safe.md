---
task: dev-mdns-unit-root-safe
status: passed
p0: 0
p1: 0
---

# Review: dev-mdns-unit-root-safe (code-reviewer)

The owner approved the `dev/**` and `.claude/skills/local-ops/SKILL.md` edits for this task on 2026-12-06.

## Changed paths

- `dev/food-orders-mdns@.service`:
  - `ExecStart=/usr/local/lib/food-orders/mdns-publish.sh %i`, with no home path;
  - `DynamicUser=yes`, `NoNewPrivileges`, `ProtectHome`, `ProtectSystem=strict`, `PrivateTmp`, `ProtectKernelTunables`;
  - `RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK` (netlink for `ip`);
  - an empty `CapabilityBoundingSet=`.
- `.claude/skills/local-ops/SKILL.md` and `docs/runbook-local.md`: the printed install steps, the migration note, the restart rows, and the "read the script before `sudo install`" advice.
- `docs/design/01-system-overview.md`: only the mDNS box and the "Names" bullet.
- `docs/tasks/design-doc-tradeoffs.md`: one personal home path replaced by `~/` (found by the security review).

`dev/mdns-publish.sh` is unchanged on purpose.

## Checks

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Check | Result |
|---|---|
| `bash -n dev/mdns-publish.sh` | exit 0 (`mdns-bash-n.log`; rerun after the edits, ok) |
| `shellcheck` | not installed (`mdns-shellcheck.log`) |
| `systemd-analyze verify dev/food-orders-mdns@.service` | exit 1 with one warning, "Command /usr/local/lib/food-orders/mdns-publish.sh is not executable: No such file or directory". Expected: the install step has not been done on this machine. No other warning (`mdns-verify.log`; rerun after the edits, same result) |
| `grep /home/` over dev, `.claude/skills`, the runbook and the design doc | one hit, in `docs/runbook-local.md:644`, as explanatory text with the `<login>` placeholder (`mdns-grep.log`) |
| `make check` | exit 0 (`mdns-check.log`) |

The executor also read `/usr/share/dbus-1/system.d/avahi-dbus.conf`: any user may send to `org.freedesktop.Avahi`, and only `Server.SetHostName` is denied. `avahi-publish` doesn't call it, so `DynamicUser=yes` should work. **It is not proven**; avahi's own limits weren't tested.

## Findings: P0 0, P1 0, P2 4, all fixed

- Unit comment "section 2" → "sections 2 and 5". **Fixed.**
- Unit comment "see the card notes" pointed at a card that will move → now points at the runbook's "Check" bullet. **Fixed.**
- `ps -o user=` may print a number or a temporary name for a dynamic user → the runbook now says that is fine. **Fixed.**
- The migration note could say more about `enable --now` on an installed instance and about `daemon-reload`. It works as written. **Not changed.**

## Unverified (owner acceptance on the laptop)

- The service is active, and `ps -o user= -C avahi-publish` is not `root`.
- Avahi accepts the publish from the dynamic user. If it doesn't, delete `DynamicUser=yes` and keep the rest.
- An iPhone resolves both names.
- After editing `dev/mdns-publish.sh` in the repo, the running service keeps using the old copy until it is installed again.

## Not done (owner's call)

- The old home path stays in earlier commits (MDNS3). Rewriting history is only worth it if the repo will be public.
