---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [design-doc-system-overview]
securityReview: required
---

# Design doc 3/4: how the backend works (data, order lifecycle, payments, staff session, status log)

Planned 2026-12-04. This is the third of four doc cards; see `design-doc-system-overview` for the set and the open decisions DD-1 to DD-4. It writes `docs/design/03-backend-architecture.md`, or the DD-1 equivalent. It can run before or after `design-doc-app-architecture` (they write different files), but not at the same time as another card that edits `docs/design/README.md`.

**Docs only.** Never edit `CLAUDE.md`, the API table, any other doc, or code. This doc **explains** the contract. It does not restate the whole API table: it links `CLAUDE.md` "Backend" for the exact responses.

**Security review required.** This doc explains the staff gate, the session, the brute-force lock, the payment routes and their accepted risks, and the status log. That is an attack-surface description. The reviewer checks four things:

- nothing is described as safer than it is (for example "the login protects the orders": it does not);
- every accepted risk from `CLAUDE.md` that touches these parts is kept, with nothing softened or dropped;
- no secret, token, hash or example credential appears;
- no new operational detail is published beyond what `CLAUDE.md` and `docs/deploy.md` already say.

## Sources

- `CLAUDE.md`: Backend (all of it: API table, Order rules, Payment expiry and the payment routes, the two QR sections, Size limits, Code, Storage with every schema step, Payment by bank transfer, Shop and bank settings, Exporting a month, Staff ID and password, Staff session, Order status log), Known limitations.
- `docs/staff-session-header-decision.md`.
- `backend/bin/server.dart`.
- `backend/lib/database.dart`: the schema steps. Count them from `PRAGMA user_version` in the code, not from the text.
- `backend/lib/orders_api.dart`: the routes, the guarded `UPDATE ... WHERE`, `expirySweepInterval`, the lazy check, the stream.
- `backend/lib/staff_gate.dart`, `staff_sessions.dart`, `staff_api.dart`, `order_status_log.dart`, `menu_api.dart`, `images_api.dart`, `menu_image.dart`, `shop_settings.dart`, `vietqr.dart`, `orders_export.dart`, `orders_report.dart`, `report_*.dart`, `xlsx_writer.dart`, `no_sniff.dart`.
- `lib/shared/models/order.dart` (`OrderStatus`, `PaymentMethod`, `toJson`).
- `backend/test/*_test.dart`: use it to confirm behaviour where the code alone is unclear, and name the test file in the footer.

## Goal

The owner and a future maintainer can see how an order moves through the system, which rules the server enforces, and where each rule lives in the code, without reading the 300-line `CLAUDE.md` Backend section first.

## Requirements

1. **Backend shape:**
   - one `shelf` process;
   - how `server.dart` combines the APIs;
   - request logging;
   - `nosniff`;
   - the bind address;
   - the startup lines for the settings, giving only the variable names, as the code prints them.

   Include one diagram of the modules and which one owns which route.
2. **Data model:**
   - the five tables (`orders`, `menu_items`, `toppings`, `staff_sessions`, `order_status_log`) with their main columns, read from `database.dart`;
   - that order items are stored as a JSON string;
   - `rowid` order;
   - no foreign key from the log.

   Add a table of the schema steps (number, what it did, whether it can be undone, read from the code). The rule "add a step, never edit a shipped one" goes here, with the dated-backup advice as a link (not repeated commands).
3. **Order lifecycle state machine.** This is the centre of the doc:
   - an ASCII state diagram of the statuses `awaiting_payment`, `preparing`, `paid`, `finished` and `cancelled`, with the edges labelled by route (`POST /orders`, `PATCH`, `confirm-payment`, `switch-to-cash`, `staff-switch-to-cash`, `renew-payment`, expiry sweep or lazy check) and by payment method (`cash`, `bank_transfer_static`, `bank_transfer`);
   - a **transition table** next to it, which is the reference when the diagram is too dense;
   - the special rules, in plain words: cancelled is final; the no-op rule wins; `cancelled` to `cancelled` clears an expiry deadline; cash can't go to `paid`; every write is a guarded `UPDATE ... WHERE` (409 on a race); a status change clears `paymentDueAt`; `paymentDueAt` on a cancelled order is how an expiry is told from a staff cancel.

   Each edge is checked against `orders_api.dart` **and** a test, and the footer names them. If the code and `CLAUDE.md` disagree, the doc follows the code and the executor reports the difference as a finding. Do not fix it.
4. **Payment flows:** one diagram each.
   - **Cash.**
   - **Static QR (`bank_transfer_static`):** the image comes from `STATIC_QR_IMAGE` through `GET /payment-info` and `GET /images/{file}`; there is no deadline; staff confirm by hand; the order goes to `paid`.
   - **The old QR with an amount (`bank_transfer`):** **suspended for new orders** (503), but still working for orders already stored; VietQR payload built on the server, 5-minute window, 15-second sweep, renew and switch inside 15 minutes.

   Say plainly that the app never moves money and that payments are matched by hand.
5. **Staff gate and session:**
   - the five session routes and the password-only export;
   - which header is used and why not `Authorization` (one line, link the decision doc);
   - 16 hours, no refresh, 20 live sessions with the oldest ended;
   - only an HMAC of the token is stored;
   - all sessions are deleted at startup;
   - the one in-memory lock (5 wrong passwords in 60 seconds) and exactly which requests it counts and refuses;
   - that the login is a convenience gate, not a data gate.

   Include a sequence diagram of login, a staff action and the 401 that leads back to login. Do not describe how to attack it beyond what `CLAUDE.md` already states.
6. **Order status log:** what is recorded and what is not; `actor_kind` values as found in the code; written in the same transaction as the change; a ring buffer of 50,000 rows; no screen reads it yet (only the `sqlite3` CLI); the privacy rule.
7. **Other backend parts, briefly:** the menu and pictures (no upload; the name rule); the export (CSV and two xlsx reports, which count `finished` only, and the `placedAt` date taken from the customer's clock); the size limits and caps (10,000 orders, 500 returned, 50 lines). One short paragraph each, with links.
8. **Accepted risks touching these parts,** copied in meaning (not softened) from `CLAUDE.md`, each with a link to the section it comes from. As of 2026-12-04 these are:
   - customer routes have no authentication;
   - `GET /orders` and the stream are open;
   - prices are trusted from the client;
   - static orders never expire;
   - the lock can be held by anyone on the network;
   - one shared staff login;
   - a token is readable by an injected script.
9. **Planned, kept separate.** Add a "Planned, not in the code yet" box listing:
   - server-side pricing (MENU-DB3, PS-1 and PS-2);
   - the customer order key and `/my-orders*`;
   - the staff-only `GET /orders` and stream;
   - the rate limit, ceiling and caps;
   - `TRUSTED_PROXIES`;
   - schema step 13.

   Link the card map in `public-site-contract.md`, at its path at execution time. Before writing, check `docs/tasks/done/` and the code; describe anything that has shipped as shipped and remove it from the box.
10. **"Checked against:" footer** on every section.

## Accuracy rule

- The code and tests at execution time decide what is shipped. `CLAUDE.md` describes some planned behaviour in the present tense; the "Contract ahead of code" note says which parts. Note also that `docs/tasks/` still holds active `status-finished-docs`, `staff-login-docs` and `qr-static-docs` cards: decide whether `finished`, the staff session and the static QR have shipped **from the code** (they appear to have; check), not from where a card sits.
- Nothing invented. Every number (15 seconds, 5 minutes, 16 hours, 20 sessions, 50,000 rows, 5 per 60 seconds) is read from a constant in the code, and the constant's name goes in the footer.

## Non-goals

- Rewriting or shortening the `CLAUDE.md` contract.
- Fixing a mismatch (report it instead).
- The trade-off reasoning (card 4; here one line and a link).
- Commands for the owner (link the runbook).
- A PDF.

## Tests

None (docs).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Every state-machine edge, number and rule traces to code and a test named in the footer. Nothing invented | `code-reviewer` (review) |
| Accepted risks are complete and not softened. No secret or example credential. No operational detail beyond `CLAUDE.md` and `docs/deploy.md` | `security-reviewer` (review) |
| Planned items are marked and not described as current; shipped-ness was decided from the code | `code-reviewer` (review) |
| Any code-versus-`CLAUDE.md` mismatch found is listed in the executor's report, not silently resolved | review of the report |
| Diagrams follow DD-2 | reviewer |
| Diagrams read correctly in the owner's viewer | owner acceptance, "unverified" until done |
| Only the doc file (and the index line) and this card changed | `git diff --stat`, `git status --short` |
| `make format-check` exit 0; `make check` exit code recorded | gates. Same known pre-existing `make analyze` failure as card 1 (exit 2, 37 infos, local Flutter 3.50.1, as of 2026-12-04). Record it; no Dart file in the diff |

## Environment limits

Agents can't run the backend against a browser, scan a QR, or open Excel. Anything resting on those stays "unverified".
