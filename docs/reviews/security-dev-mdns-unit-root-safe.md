---
task: dev-mdns-unit-root-safe
status: passed
p0: 0
p1: 0
---

# Security review: dev-mdns-unit-root-safe

Gates and checks: see `docs/reviews/execute-dev-mdns-unit-root-safe.md`.

## Result: P0 0, P1 0, P2 3

**The privilege boundary is sound.** The script is installed to a root-owned folder (`install -d -m 755 -o root -g root`) and file (`install -m 755 -o root -g root`). `install` writes a fresh file and doesn't follow a symlink at the destination. A normal user can no longer write anything that root, or the service, runs. The sandbox options stay even in the documented root fallback. The published address is unchanged, and a compromised publisher no longer has root.

## Findings

- **P2-1:** the owner copies a repo file as root. If something running as the owner edits `dev/mdns-publish.sh`, the owner would then install it. The docs now tell the owner to read both files, or run `git diff`, before `sudo install` / `sudo cp`. **Fixed** in the skill and the runbook. A printed `sha256sum` would be stricter.
- **P2-2:** if avahi refuses a dynamic user, the service runs as root with the same sandbox. That is a known downgrade. A drop-in override would keep the repo unit unchanged. **Accepted;** the fallback is documented.
- **P2-3:** correctness risks that could block publishing (the dynamic user and D-Bus, `ProtectSystem=strict`, the address families) look fine by reading. **Owner check.**

## Personal data

- The login name was in `dev/food-orders-mdns@.service`. **Removed.**
- It was also in `docs/tasks/design-doc-tradeoffs.md:113`, in a path I wrote. **Removed.**
- It is still in old commits: `f4f3611` ("Move repository") and `e288da6`. All of these are unpushed.
- `sample/.~lock.Chi tiet 1 thang.xlsx#` (a LibreOffice lock file) is tracked and contains the login name. Removing it from git is the owner's call.
- `docs/deploy.md:935-936` has `/home/quan38/.ssh`, which looks like a real login name. It is outside this card.

## Unverified

The service on the laptop, avahi accepting the dynamic user, `systemd-analyze verify` on the installed unit, and an iPhone resolving both names.
