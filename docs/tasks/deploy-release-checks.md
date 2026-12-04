---
executor: task-executor
scopes: [dev-infra, docs]
workKinds: [infra, documentation, quality-gate]
blockedBy: [status-finished-docs, staff-login-docs, qr-static-docs]
---

# Deploy: env example and post-deploy checks for the status, staff-login and QR-image release

Planned 2026-12-04, at the owner's request ("yes, write the card and execute it"), from the deploy-readiness check after the three docs cards. Those three cards are reviewed (`passed`, P0 0, P1 0) but not archived yet: their only open row is a green `make check`, which fails locally only on Flutter 3.50.1 deprecation infos. The owner asked for this card now, so its `blockedBy` is satisfied by their reviewed state, not by `done/`. Its archive waits for theirs.

## Sources

- `deploy/docker/backend.env.example`;
- `docs/deploy.md` section 8 ("Checks after setup"), 11a.3 (the env files), 11a.7 ("Checks"), 5.5 and 11a.11 (`STATIC_QR_IMAGE`);
- `CLAUDE.md` "Shop and bank settings", "Storage" (schema steps 9 to 12), "Staff session";
- `backend/lib/shop_settings.dart` (startup lines);
- `backend/lib/database.dart` (`user_version`).

`docs/deploy.md` carries the owner's uncommitted edits in 11b: leave those lines untouched.

## Goal

- **`deploy/docker/backend.env.example`:**
  - add a commented `#STATIC_QR_IMAGE=qr-thanh-toan.png` (placeholder name, neutral) with a one-line comment: the file name of the payment QR picture in the images folder, enables "Chuyển khoản", needs no `BANK_*`, see `docs/deploy.md` 11a.11;
  - fix the bank comment: the `BANK_*` values only serve orders already stored with the suspended QR-with-amount transfer; new ones answer 503 "Bank transfer is suspended" whatever is set.
  - Fake values only, no real ones.
- **`docs/deploy.md` section 8:** add owner checks for this release, each with the exact command or click:
  - the schema reached version 12 after the first start (a read-only `sqlite3` `PRAGMA user_version` on the live database, run as the service user, like 9.4);
  - the log shows `static QR transfer: enabled`, when `STATIC_QR_IMAGE` is set;
  - one "Chuyển khoản" order end to end: the cart offers it; the payment page shows the picture; staff "Đã nhận chuyển khoản" gives "Đã thanh toán"; "Đánh dấu đã phục vụ" gives "Đã phục vụ";
  - signed in, a status change and a price or sold-out change work without the password, and the month export asks for the password;
  - after a backend restart staff must sign in again.
- **`docs/deploy.md` 11a.7:** the same checks, adapted to the Docker paths and commands (`sudo -u '#10001'`, `/var/lib/food-orders/data/orders.db`, `docker compose logs`).

## Non-goals

- Any code.
- `compose.yaml` (the read-only images mount stays a follow-up).
- The deploy guide's other sections.
- The owner's 11b lines.
- Committing.

## Tests

None (no code). Re-read each command against the files it names:
- the paths and users in `deploy/food-orders-backend.service` and `deploy/docker/compose.yaml`;
- the startup line text in `shop_settings.dart`;
- the final step in `database.dart`.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The env example names `STATIC_QR_IMAGE` with a fake neutral name, and the bank comment matches the suspension | `code-reviewer` (review) |
| The new checks' commands match the real paths, users, startup line and schema version | `code-reviewer` (review) |
| No real env value, secret or personal detail | `code-reviewer` (review) |
| The owner's 11b edits are untouched | `git diff` in the review |
| `make check` green | `make check` exit 0 (gate); locally blocked by the Flutter 3.50.1 infos as for the three docs cards |
| The owner runs the checks on the server | owner acceptance, "unverified" until done |
