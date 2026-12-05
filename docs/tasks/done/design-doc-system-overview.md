---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [public-site-contract]
securityReview: required
---

# Design doc 1/4: system overview and diagrams (what runs where)

Planned 2026-12-04 from the owner's request "draw system design, architecture explanation and tradeoffs". This is the first of four doc cards: `design-doc-system-overview` (this one), `design-doc-app-architecture`, `design-doc-backend-architecture` and `design-doc-tradeoffs`, plus the optional `design-doc-claude-pointer`. This card also creates the folder and its index.

**Docs only.** No code, no config, no tooling. **Never edit `CLAUDE.md`, `docs/deploy.md`, `docs/runbook-local.md`, any Caddyfile, `compose.yaml` or `dev/**`.** If one of them looks wrong, list it in the executor's report as a finding. Do not fix it here.

**Security review required.** This doc draws the network exposure: which ports are open, what the proxy enforces (the 64 KB limit, the website password gate), where the secret files and data folders are, and how the backend is kept off the network (`127.0.0.1`, no published 3000). A wrong diagram here could lead the owner to a wrong server setup, for example opening port 3000 or putting the images folder over the data folder. The reviewer checks that nothing understates a risk and that no secret value or real host, IP or user name appears.

## Open decisions this card depends on

These are listed in the planner's report. The executor asks the owner before writing and records each answer, with its date, at the bottom of this card. If the owner gives no answer, the executor uses the default below and says so in the card.

| Id | Decision | Planner default |
|---|---|---|
| DD-1 | Where the doc lives and its file names | a new folder `docs/design/` holding `README.md` (index and reading order), `01-system-overview.md` (this card), `02-app-architecture.md`, `03-backend-architecture.md` and `04-tradeoffs.md`. Alternative: a single `docs/system-design.md` written by the four cards one after another |
| DD-2 | Diagram format | **plain ASCII** inside fenced ```` ```text ```` blocks, at most 100 columns wide, no tabs. Reasons: the repo already draws ASCII diagrams (`docs/deploy.md` section 2 and 11b.1, `docs/journey.md`); no Markdown file in the repo uses Mermaid; ASCII reads the same in a terminal, an editor, on GitHub and in a PDF printed from the rendered page. Alternative: Mermaid, which renders on GitHub but shows as source code in a terminal and in most local viewers, and needs JavaScript for a PDF |
| DD-3 | Language | English, like every other doc in `docs/`, with the Vietnamese UI wording quoted as it appears ("Chuyển khoản", "Đã phục vụ"). Alternative: Vietnamese, or English with a Vietnamese summary at the top of each file |
| DD-4 | "As of" stamp | each file starts with "Describes the code as of <date>, commit <short sha>" (the executor fills in `git rev-parse --short HEAD`) |

## Sources (read before writing)

- `CLAUDE.md`: Layout, Running, Backend (intro, the "Contract ahead of code" note, the API table header, the Caddy paragraph after "Staff session"), Size limits, Storage, Notifications, "Why SSE uses `request.hijack()`".
- `docs/deploy.md`: 1, 2, 4.2, 5.3 to 5.8, 7, 9, 11, 11a (all of it) and 11b.1.
- `docs/runbook-local.md`: 1, 5, 9. Also `.claude/skills/local-ops/SKILL.md`.
- `deploy/Caddyfile`, `deploy/docker/Caddyfile`, `deploy/docker/compose.yaml`, `deploy/docker/*.env.example` (names only), `deploy/food-orders-backend.service`, `deploy/build.sh`, `deploy/backup.sh`, `backend/Dockerfile`, `backend/.dockerignore`.
- `dev/Caddyfile`, `dev/nginx.conf`, `dev/mdns-publish.sh`, `dev/food-orders-mdns@.service`.
- `lib/customer/main.dart`, `lib/restaurant/main.dart`, `lib/dev/demo.dart`, `lib/shared/api/order_api_client.dart` (base URL `/api`, the SSE reader), `lib/shared/api/order_repository.dart`.
- `backend/bin/server.dart` (bind address, logging, `no_sniff`, how the APIs are combined) and `backend/lib/orders_api.dart` (the stream handler, `hijack`, the 30-second ping).
- `docs/journey.md`, steps 2 and 4 to 7. This is **history**: where it disagrees with the current code (for example its hard-coded `sample_menu.dart`), the code wins.

## Goal

The owner, who is new to Flutter, and a future maintainer can answer these from one page of diagrams and short text: what the parts are, where each one lives in the repo and on the server, and how a request travels. The doc answers the owner's earlier questions directly, in a short "Common questions" section:

- what is front end and what is backend;
- why `backend/Dockerfile` sits in `backend/` but the compose stack sits in `deploy/docker/` (the build context is `backend/`; the stack also runs Caddy and the backup job);
- where the web builds live on the server (`/var/www/food-orders/customer` and `/restaurant`), and that they are plain files, not containers.

## Requirements (content of `01-system-overview.md`)

1. **Components:**
   - the two Flutter web apps: two entry points and two separate web builds;
   - `lib/shared/` and what it holds;
   - `lib/dev/demo.dart`, which is dev only;
   - the `shelf` backend, in one process;
   - SQLite, which is one file and not a database server;
   - the images folder;
   - Caddy, or the optional nginx locally.

   Give one line each with the repo path. Include a component diagram.
2. **Request flow:**
   - the browser loads the app from its host, then calls `/api/...` on the same host;
   - Caddy strips `/api` (`handle_path`), applies the 64 KB body limit and forwards to the backend on `127.0.0.1:3000`, or `backend:3000` in Docker;
   - so the calls are same-origin and need no CORS.

   Show it as a sequence diagram for one `POST /orders`. On the deployed path, also show the website password gate (`basicauth`, `import demo_gate`) in front of both hosts. Say in one sentence that the gate is a deploy-only layer that the local `dev/Caddyfile` does not have.
3. **SSE flow:**
   - one diagram from an order change, through `OrderApiClient.streamUpdates` (`package:http` streaming, not `EventSource`), to `OrderRepository` and the screen;
   - the first line `: connected`, the 30-second ping, the client's 2-second reconnect;
   - why `request.hijack()` is used: a short summary of CLAUDE.md, and what it costs (it bypasses the shelf middleware).

   Check each fact in `orders_api.dart` and `order_api_client.dart`.
4. **Deployment topology, both paths.** Draw one diagram per path and add a side-by-side table that repeats `docs/deploy.md` 11a.1. Do not invent new rows.
   - **systemd:** Caddy from apt; the backend bundle in `/opt/food-orders/bundle`; the data in `/var/lib/food-orders/`; the secrets in `/etc/food-orders/backend.env` and `/etc/caddy/food-orders-auth.env`; the backups.
   - **Docker:** the `caddy:2.6.2` container with the read-only web mounts; the `backend` container with `/var/lib/food-orders/data` mounted at `/data`, with no published port and on the private network; the `backup` service with `network_mode: none` under the `tools` profile; the secrets in `/etc/food-orders/backend.env` and `/etc/food-orders/caddy.env`; the named volumes `caddy_data` and `caddy_config`; the source in `/opt/food-orders-src`.

   For both paths state:
   - only 22, 80 and 443 are open;
   - 3000 is never open or published;
   - Docker-published ports bypass `ufw`;
   - the images folder is public and must never be the data folder.

   Give the names of the secret files only, never their values or example values.
5. **Local dev topology:**
   - `customer.local` and `restaurant.local` from `/etc/hosts`;
   - Caddy on port 80 routes `/api/*` to `:3000` and the rest to the dev servers `:8080` and `:8081`;
   - phones reach the laptop over mDNS (`avahi-publish`, the template unit, and the "restart after a network change" gotcha);
   - there is no gate locally.

   Point to the `local-ops` skill and the runbook for the commands. Do not copy the commands.
6. **Where things live:** one table with three columns: repo path, what it is, and where it ends up (in the browser, on the server's disk, in a container). It covers `lib/customer`, `lib/restaurant`, `lib/shared`, `lib/dev`, `backend/`, `deploy/`, `deploy/docker/`, `dev/`, `web/`, `docs/` and `test/`.
7. **Planned work, kept separate:** a short "Planned, not in the code yet" box. It says the public customer site work will change this picture (`GET /orders` and the stream become staff only, customers get a per-order key and `/my-orders*`, the customer host forwards only the customer routes, and the website password gate comes off the customer host last). Link the card map in `docs/tasks/done/public-site-contract.md`. **Do not draw the planned topology as current.** Before writing, check whether any `public-site-*`, `order-key-*`, `staff-orders-feed-*`, `order-abuse-limits-*` or `menu-db3-*` card is already in `docs/tasks/done/`, and confirm the change in the code. If one has shipped, describe that part as shipped, cite the code, and say which cards are still planned.
8. **Index:** create `docs/design/README.md`, or follow the DD-1 answer. It gives the reading order, one line per file, the "as of" stamp rule, the legend for "Shipped" and "Planned" markers used by all four files, and a note that `CLAUDE.md` stays the authoritative source when the two disagree.
9. **Sources footer:** every section ends with a "Checked against:" line that lists the files, and functions where useful, that its statements were checked against.

## Accuracy rule

- **Every statement must be checked against the code or config as it is at execution time.** `CLAUDE.md` now mixes shipped behaviour with the planned public-site contract. Its Backend intro, for example, already describes a staff-only stream and per-customer streams, which are planned. So for anything named in the "Contract ahead of code" note, the **code** decides what "shipped" means.
- Nothing invented. When something can't be confirmed from a file, leave it out or mark it "unverified".
- Never write a real host name, IP address, user name, password, hash or token. Use the placeholders that `docs/deploy.md` uses (`customer.example.com`, `SERVER_IP`, `SSH_USER`). Note that `docs/deploy.md` 11b.1 contains an example user name; do not copy it.

## Non-goals

- The architecture explanation (cards 2 and 3) and the trade-offs (card 4). Link them by file name only.
- Step-by-step commands. Link `docs/deploy.md`, the runbook or the skill instead.
- Translating the doc.
- A PDF.
- Changing any other file.

## Tests

None (docs). Check each statement against the files listed in its "Checked against:" line.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Every claim traces to a named file. Nothing invented. Planned items are marked and not drawn as current | `code-reviewer` (review) |
| Exposure and secrets are described correctly (ports, `127.0.0.1` / no published 3000, gate, 64 KB, images folder), with no secret value and no real host, IP or user name | `security-reviewer` (review) |
| The owner's three questions are answered in "Common questions" | `code-reviewer` (review); owner acceptance |
| Diagrams use the DD-2 format, fit within 100 columns and use no tabs | reviewer reads the file (`grep -nP '\t'` finds nothing) |
| Diagrams read correctly where the owner reads them (GitHub, editor, terminal) | owner acceptance, "unverified" until the owner looks |
| Only `docs/design/README.md`, `docs/design/01-system-overview.md` and this card changed | `git diff --stat` and `git status --short` in the review |
| `make format-check` exit 0 | gate |
| `make check` ran and its exit code is recorded | gate. **Known:** as of 2026-12-04 `make check` stops at `make analyze` with exit 2, on 37 pre-existing analyzer infos from the local Flutter 3.50.1, in Dart files this card does not touch. The review records the exit code and the number of infos, and confirms the diff holds no Dart file. If the count differs from 37, report it. Whether a pre-existing `make check` failure blocks archiving is the owner's call (see the planner's open decision DD-8) |

## Environment limits

Agents can't open a browser, a PDF viewer or GitHub's renderer, and can't reach a server. How the diagrams render is owner acceptance.

## Owner answers (2026-12-05)

The owner said "run design-doc-system-overview with defaults" (2026-12-05, relayed by the orchestrating agent), so DD-1 to DD-4 take the planner defaults:

| Id | Answer (2026-12-05) |
|---|---|
| DD-1 | Default: a new folder `docs/design/` with `README.md` and `01-system-overview.md` (this card); cards 2 to 4 add `02-app-architecture.md`, `03-backend-architecture.md`, `04-tradeoffs.md` |
| DD-2 | Default: plain ASCII diagrams in ```` ```text ```` blocks, at most 100 columns, no tabs |
| DD-3 | Default: English, quoting the Vietnamese UI wording as it appears |
| DD-4 | Default: each file starts "Describes the code as of <date>, commit <short sha>"; written as 2026-12-05, commit `f6d5c9a` (`git rev-parse --short HEAD` at execution) |
