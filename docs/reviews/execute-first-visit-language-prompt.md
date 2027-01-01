---
task: first-visit-language-prompt
status: passed
p0: 0
p1: 0
---

# Review: ask for the language on the first visit to the customer site

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1399 app tests, 1240 backend tests) | reviewed candidate |
| `make -j6 --output-sync=target check` | 0 (1400 app tests, 1240 backend tests) | final candidate, after the P2 fixes and archiving |

No security review: no endpoint, parsing, dependency or network change; it reuses the saved language code.

## Findings (code-reviewer, round 1: P0 0, P1 0, P2 4)

- **P2-1, tested, no code change.** A fast double tap might close the page under the question. The new test taps twice before the next frame and passed on the reviewed code: Flutter ignores the second tap. The test stays.
- **P2-2, fixed.** The blocked-storage test now restarts the widget within one page load, so it would catch a repeated question.
- **P2-3, fixed.** The dialog now has a screen-reader label with the question; before, it had none of its own.
- **P2-4, done by archiving.** The `docs/decisions.md` rows link to the card in `done/`.

No P0 or P1, so there was no second round.

## Decisions made during the work

- **The language is saved once, after the dialog closes,** not inside the tap. The result is the same as the card's, and every way of closing uses one line of code.
- **The `docs/decisions.md` rows sit among the 2026-12-30 rows,** because the open pull requests #11 and #12 also add rows near the bottom and all should merge in any order.
- `CLAUDE.md` got only the sentence the owner approved for this task.

## Unverified (owner)

- In a real browser: the question in a private window, a pick surviving a reload, and the browser's back button.
- The names in Lao, Russian, Japanese, Chinese and Korean on a phone on mobile data (fonts load on demand).
- What a screen reader says.
