---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [design-doc-system-overview, design-doc-app-architecture, design-doc-backend-architecture]
securityReview: required
---

# Design doc 4/4: trade-offs and decision record

Planned 2026-12-04. This is the last of the four doc cards; see `design-doc-system-overview` for the set and DD-1 to DD-4. It writes `docs/design/04-tradeoffs.md`, or the DD-1 equivalent. It runs after cards 2 and 3 so that it can link their sections and describe the same facts in the same words.

**Docs only.** Never edit `CLAUDE.md`, `docs/ci-cd-decisions.md`, `docs/staff-session-header-decision.md`, `docs/deploy.md` or code. This doc **collects and links** existing decisions. It never makes or changes one.

**Security review required.** Several entries are security choices (the website password gate, the shared staff account, the session header against a cookie, in-memory locks, trusting client prices) and the doc ends with the known limitations and risks. The reviewer checks that no risk is softened or left out, that "planned" fixes are not presented as done, and that nothing publishes operational detail beyond `CLAUDE.md` and `docs/deploy.md`.

## Sources

- `CLAUDE.md`: every owner decision with its date, Dependencies, Architecture invariants, "Why SSE uses `request.hijack()`", Staff ID and password, Staff session, the two QR sections, Known limitations, the Safety policy's known accepted risk.
- `docs/deploy.md` 1 (VM against PaaS), 2, 5.6 (the gate, HOST3), 11 (known risks), 11a.1 (Docker or systemd), 11b.1 ("Why the frontend is not in Docker").
- `docs/ci-cd-decisions.md`: HOST*, DOCKER1 to DOCKER10, the CI/CD decisions.
- `docs/staff-session-header-decision.md`.
- `docs/journey.md`: step 2 (one project, two entry points), step 3 (`ChangeNotifier`), step 5 (Caddy over nginx locally), step 7 (shelf and SSE, the hijack fix). History only.
- `docs/tasks/done/public-site-contract.md` (decisions PS-1 to PS-23) and `docs/tasks/done/menu-db3-backend-pricing.md`, for the planned items. Use their paths at execution time; more of them may have moved to `docs/tasks/done/`.
- Archived cards and reviews in `docs/tasks/done/` and `docs/reviews/`, where a decision was recorded there (for example `i18n-multi-language-decisions.md`).
- Files 01 to 03 of the design doc.

## Goal

For each major choice, a reader sees what was chosen, what the alternatives were, why the choice was made and what it costs, with a link to where the decision is recorded. This lets a future maintainer tell a deliberate trade-off from an accident.

## Requirements

1. **One entry per decision, all in the same shape:**
   - Chosen;
   - Alternatives considered;
   - Why (with source link and date);
   - Cost and risks;
   - Status: Shipped, Planned, or Open;
   - Revisit when (only if the source says).

   A short summary table at the top lists every entry.
2. **Entries.** Each one must trace to a source. The sources the planner found are listed; the executor confirms each.

   | # | Decision | Where the reasoning is recorded (planner's finding) |
   |---|---|---|
   | T1 | Flutter **web** for both apps rather than native mobile apps | **No recorded rationale found.** `journey.md` 1 only says "web-only" in passing. See rule 3 |
   | T2 | One Flutter project with two entry points rather than one combined app or two projects | `journey.md` 2; `CLAUDE.md` Layout ("Two `main.dart` files are intentional ... deployed to different domains") |
   | T3 | Dart `shelf` + one SQLite file on a VM rather than a hosted database or PaaS | `docs/deploy.md` 1 (always on, persistent disk, long-lived SSE connection); `journey.md` 7; 11b.1 "No managed database" |
   | T4 | SSE rather than WebSocket or polling; and `request.hijack()` | `hijack`: `CLAUDE.md` and `journey.md` 7a. **SSE against WebSocket or polling: no recorded comparison found** (rule 3). The only recorded consequence is the 2-second reconnect in Known limitations |
   | T5 | No state-management package | invariant 5; `journey.md` 3 ("For a prototype at this scale that's enough") |
   | T6 | One shared staff account with many sessions, rather than per-person accounts | `CLAUDE.md` Staff session (owner decisions 2026-11-26); Known limitations ("needed before real customers") |
   | T7 | `X-Staff-Session` header in `localStorage`, rather than `Authorization` or a cookie; no refresh token; no "who am I" route | `docs/staff-session-header-decision.md`; `CLAUDE.md` Headers, Staff session |
   | T8 | Prices trusted from the client today; prices from the menu planned (MENU-DB3) | `CLAUDE.md` Known limitations; PS-1 and PS-2; `menu-db3-backend-pricing`. **Planned**, unless the code shows it has shipped |
   | T9 | The Caddy basic-auth website password gate (one shared password on both sites) | `docs/deploy.md` 1 and 5.6 (HOST3 = A, 2026-11-13); `ci-cd-decisions.md`. Planned change: off the customer host last (PS-17, PS-18) |
   | T10 | Docker as an **alternative** to systemd, not a replacement | DOCKER1; `docs/deploy.md` 11a.1 |
   | T11 | Web builds are not in Docker (built on the laptop, served from read-only mounts by stock Caddy) | DOCKER4; `docs/deploy.md` 11b.1 |
   | T12 | The static QR **image** from a third-party service, rather than a VietQR generated by the server; the old QR with an amount suspended, not removed | `CLAUDE.md` "The no-amount QR is an image" and "Payment by bank transfer" (owner decided 2026-11-26) |
   | T13 | In-memory locks and limits: the staff lock is global, in memory and lost at restart | `CLAUDE.md` 429 bullet and weak points. Planned additions (per-client rate limit, `TRUSTED_PROXIES`, PS-12 to PS-16 and PS-23) are marked **Planned** |
   | T14 | Caddy over nginx (nginx config kept for a later move) | `journey.md` 5; `dev/nginx.conf` |
   | T15 | The proxy enforces the 64 KB body limit and the backend binds to `127.0.0.1` | `CLAUDE.md` Size limits |
   | T16 | Two new dependencies only with approval (`intl`, `flutter_localizations`, `crypto`); `shared_preferences` rejected | `CLAUDE.md` Dependencies (LANG3, 2026-11-23; `crypto` 2026-11-26; extended by PS-5 if recorded) |

   The executor may add an entry only if it has a written source. The executor may not drop T1 to T16. An entry without a source is kept under rule 3.
3. **No invented reasons.** Where no record gives the reasoning (T1, and the SSE-versus-alternatives half of T4, as far as the planner could find), the entry gives:
   - "Chosen";
   - the observable facts (what the code does);
   - "Why: **not recorded**";
   - the alternatives, described neutrally, with their usual costs written as general knowledge and labelled as such, not as this project's reasoning.

   It also adds the item to a final **"For the owner to confirm"** list. The executor does not guess the owner's motive.
4. **Known limitations and risks:** a closing section that covers **every** item of `CLAUDE.md` "Known limitations" and the Safety policy's accepted risk. Group them as Security, Data and money, Operations, and Unverified. Each item gets a link and its status: accepted, planned fix (with the card), or open. Planned fixes are never presented as done.
5. **Cross-links:** each entry links the section of 01, 02 or 03 where the mechanism is explained, rather than explaining it again.
6. **"Checked against:" footer** on every entry, listing the source document and section, and code where a fact about current behaviour is stated.

## Accuracy rule

As in cards 1 to 3. Two further rules apply here:

- A decision's date and wording come from its source. Never paraphrase an owner decision into something stronger or weaker.
- The status of each planned item comes from the code and `docs/tasks/done/` at execution time.

## Non-goals

- Making, reopening or recommending decisions. A "Revisit when" line appears only if a source says it.
- Editing the existing decision records.
- A PDF.

## Tests

None (docs).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| T1 to T16 are all present. Each "Why" either cites a source or says "not recorded" and appears in "For the owner to confirm" | `code-reviewer` (review) |
| No invented rationale. Dates and owner wording match the sources | `code-reviewer` (review, spot-checking every cited source) |
| Every `CLAUDE.md` Known limitation and accepted risk appears, not softened; planned fixes are marked Planned | `security-reviewer` (review) |
| Only the doc file (and the index line) and this card changed | `git diff --stat`, `git status --short` |
| `make format-check` exit 0; `make check` exit code recorded | gates. Same known pre-existing `make analyze` failure as card 1 (exit 2, 37 infos, local Flutter 3.50.1, as of 2026-12-04). Record it; no Dart file in the diff |
| The owner answers or defers each "For the owner to confirm" item | owner acceptance |

## PDF copy (owner decision DD-5, 2026-12-04)

The owner asked for the design doc as a PDF too ("save the design doc as a pdf too", 2026-12-04). When this card's doc file is done and reviewed, also produce one PDF of the **whole** design doc: the README and files 01 to 04, in order.

- Make it the same ad hoc way as the earlier PDFs in this session:
  - render the Markdown to a single HTML page in the session scratchpad;
  - print that page with headless Chrome (`google-chrome --headless=new --no-pdf-header-footer --print-to-pdf=...`), A4.
- **No repo tooling.** Don't add anything to `tool/**` or the `Makefile`. A repeatable `make pdf` would need its own card and the owner's approval.
- Keep the ASCII diagrams in a monospace font with no wrapping, so they stay aligned in print.
- Save it as `~/food-orders-architecture.pdf` (in the owner's home folder). That is outside the repo; never commit it.
- **Check it:** render the pages to images (`pdftoppm`) and look at every page that holds a diagram for broken alignment.
- **Report** the path, the page count and the commit stamp the PDF was made from. The PDF is a snapshot: it does not update when the doc changes.
