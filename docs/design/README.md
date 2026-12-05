# Design docs: how food_orders is put together

Describes the code as of 2026-12-05, commit f6d5c9a.

This folder explains the system with diagrams and short text, for the owner and for a future
maintainer. It is a reading aid, not the rulebook: **`CLAUDE.md` stays the authoritative source.
When this folder and `CLAUDE.md` disagree, `CLAUDE.md` wins** (and the difference is a bug in this
folder; please report it). For anything `CLAUDE.md` describes as "ahead of code", the code itself
decides what has shipped, and these files say so.

(Not to be confused with the top-level `design/` folder, which holds colour pictures.)

## Reading order

| File | What it answers | State |
|---|---|---|
| [`01-system-overview.md`](01-system-overview.md) | What the parts are, where each lives in the repo and on the server, how a request and a live update travel, the server and laptop layouts | written |
| `02-app-architecture.md` | How the two Flutter apps are built: boundaries, state, languages | not written yet (card `design-doc-app-architecture`) |
| `03-backend-architecture.md` | How the `shelf` backend is built: routes, staff gate and session, payments, storage | not written yet (card `design-doc-backend-architecture`) |
| `04-tradeoffs.md` | The trade-offs and accepted risks, stated plainly | not written yet (card `design-doc-tradeoffs`) |

Read them in that order; each one assumes the previous ones.

## Rules every file here follows

- **"As of" stamp:** each file starts with the line "Describes the code as of <date>, commit
  <short sha>", where the sha is `git rev-parse --short HEAD` at the time it was written. Code
  after that commit may differ; check the stamp before trusting a detail.
- **Diagrams** are plain ASCII inside ```` ```text ```` blocks, at most 100 columns wide, with no
  tabs, so they read the same in a terminal, an editor and on GitHub.
- **Language:** English. Vietnamese UI wording is quoted as the app shows it ("Chuyển khoản",
  "Đã phục vụ").
- **Sources:** every section ends with a "Checked against:" line naming the files (and functions
  where useful) its statements were checked against.
- **No secrets and no real names:** no real host name, IP address, user name, password, hash or
  token. The placeholders are the ones `docs/deploy.md` uses: `customer.example.com`,
  `restaurant.example.com`, `SERVER_IP`, `SSH_USER`.

## Markers

All four files use the same two markers:

| Marker | Meaning |
|---|---|
| **[Shipped]** | In the code (or config) at the stamped commit. The "Checked against:" line names where. |
| **[Planned]** | Agreed in `CLAUDE.md` or a task card in `docs/tasks/`, **not** in the code yet. Never drawn as current. The card that will ship it is named. |

Text with no marker describes the code at the stamped commit. "Unverified" means nobody has seen it
work in the real environment (a browser, a phone, a server); agents can't check those things.
