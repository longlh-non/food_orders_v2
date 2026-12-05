---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [public-site-contract, design-doc-system-overview, design-doc-app-architecture, design-doc-backend-architecture, design-doc-tradeoffs]
---

# Optional: point CLAUDE.md at the design doc

Planned 2026-12-04. **Optional:** run it only if the owner wants `CLAUDE.md` to link the design doc (open decision DD-6). **Editing `CLAUDE.md` needs the owner's explicit approval for this task** (Safety policy). An earlier approval, including the one given to `public-site-contract`, does not carry over. Without the approval, stop and print the proposed lines for the owner instead.

**Never run at the same time as another card that edits `CLAUDE.md`.** As of 2026-12-04 that means `public-site-contract` (mid-review, so this card is blocked by it), `public-site-docs`, `status-finished-docs`, `staff-login-docs`, `qr-static-docs` and `auto-commit-contract-docs`, plus any `public-site-*`, `order-key-*`, `staff-orders-feed-*`, `order-abuse-limits-*` or `menu-db3-*` card that updates `CLAUDE.md` in its change. Check `git status` for an uncommitted `CLAUDE.md` before starting. If it is modified, stop and ask.

**No security review.** The change is a link and one sentence; it adds no new security statement.

## Sources

`CLAUDE.md` (Layout paragraph, the "Running" pointers, the line that names the engineering contract as "the single authoritative source") and `docs/design/README.md` (or the DD-1 location).

## Goal and requirements

- Add **one** pointer to the design doc. The planner's default is one sentence at the end of the Layout paragraph: "System design, architecture and trade-offs, for reading: `docs/design/README.md` (describes the code as of its stamp; this file wins when they disagree)."
- Change nothing else in `CLAUDE.md`. In particular, do not touch the "Contract ahead of code" note.
- If the owner prefers the link only in `docs/design/README.md` (in the other direction) or nowhere, close this card without changes and record that answer here.

## Non-goals

Moving any `CLAUDE.md` content into the design doc, or the reverse.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The owner's approval for this task is recorded in this card, with its date | review |
| Exactly one added line or sentence in `CLAUDE.md`, and the link resolves to an existing file | `git diff CLAUDE.md` in the review |
| Only `CLAUDE.md` and this card changed | `git diff --stat` |
| `make format-check` exit 0; `make check` exit code recorded | gates (same known pre-existing `make analyze` failure as `design-doc-system-overview`) |
