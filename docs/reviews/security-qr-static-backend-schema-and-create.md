---
task: qr-static-backend-schema-and-create
status: passed
p0: 0
p1: 0
---

# Security review: qr-static-backend-schema-and-create

Reviewer: security-reviewer (the card has `securityReview: required`). Read-only; nothing run. **P0 0, P1 0, P2 4** (all informational or deferred).

## Checked and clean

1. **`POST /orders`.** Validation runs before any branch; `paymentMethod` must be a `String` found by exact set membership, so case, whitespace and unicode variants of `bank_transfer` are 400 and never reach the suspension check; `null` is 400 and an absent key means cash. A static order must be `awaiting_payment` with a total above 0, so no client can post it as `preparing`, `paid`, `finished` or `cancelled`. `paymentDueAt` and any unknown key are rejected. Every error is a fixed string with no request data. The 503 order (suspension, then "not set up", then 409, then the cap) reveals only whether the static QR is configured, which `/payment-info` already says publicly; no file name, folder path or existence detail appears in an error or in the startup log. The suspension catches only the exact string `bank_transfer` and PATCH never writes `payment_method`.
2. **Order cap.** Static orders never expire (the sweep, expiry, switch and confirm queries all filter on `payment_method = 'bank_transfer'`); they count toward the 10,000 cap and linger like cash orders, the accepted risk written in the contract; nothing worse.
3. **`GET /payment-info`.** `staticQrImage` is the validated `STATIC_QR_IMAGE` name (no `/`, `..` or `%`), returned only when `isServableImageFile` is true (a regular file, no symlink, at most 1 MiB); the same name is publicly served by the images route, so it reveals nothing new about the folder layout. Query parameters and headers are ignored.
4. **Step 10.** Same columns, types, NOT NULLs and PRIMARY KEY as step 1 plus step 7; the CHECK is the old one plus the new value (`status` never had one, so none is lost); `ORDER BY rowid` keeps the relative order (rowids are renumbered densely, fine for `ORDER BY rowid DESC`). No foreign keys, triggers or views reference `orders`, so the rename has nothing to rewrite. BEGIN/COMMIT wrap the DDL, the copy, the version bump and the rename; any exception rolls back and rethrows, as in step 4; a process death mid-step leaves no COMMIT, so SQLite rolls back to version 9 and a stale `orders_new` disappears with it.
5. **`paid` has no way in.** POST rejects it for every method, PATCH to `paid` is 409 for every method (after the staff check), and no route writes it; only a direct database edit could create one.
6. **Seam and folder fail closed.** The suspension flag defaults to true and `server.dart` does not touch it; a null images folder makes the static option "not set up".
7. **Old transfer routes, nothing looser.** All of them still require `bank_transfer`; static orders get 409 on confirm and switch.

## P2 (deferred, written down)

- **The QR file name is now public** (`GET /payment-info`, and already via `GET /images/{file}`): the docs must tell the owner to pick a neutral name, never one containing an account number or a name. Note added to the `qr-static-docs` card.
- `BEGIN` sits outside the `try`, so a failure to begin (for example SQLITE_BUSY from a concurrent `sqlite3` session) propagates and startup fails: fail-closed, the same as steps 3 to 9.
- The migration cannot be undone: the dated backup is required by `CLAUDE.md` and the real-database check is owner acceptance.
- The seam is a public named constructor parameter; only tests use it.
- Until the apps learn the static method, a static order posted by hand is invisible in the restaurant app and still counts toward the 10,000-order cap (bounded by the cap, only reachable when `STATIC_QR_IMAGE` is set up).
- `renew-payment` is not covered by the suspension flag: it only revives an existing expired order inside the 15-minute window and still needs `BANK_*`; the already-accepted customer-route risk.

## Needs confirmation in a real environment

Step 10 on a copy of the owner's real `orders.db` after a dated backup; that the stream parser (`streamUpdates`) skips one unparsable order (an unknown status or method) without dropping the stream, when the Flutter card ships (a note and test were added to `qr-static-shared-model-client`).
