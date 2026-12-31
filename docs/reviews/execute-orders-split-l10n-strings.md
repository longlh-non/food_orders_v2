---
task: orders-split-l10n-strings
status: passed
p0: 0
p1: 0
---

# Review: orders-split-l10n-strings

Changed: the 10 `lib/shared/l10n/app_*.arb` files (5 new keys), the generated `app_localizations*.dart`, and `lib/shared/l10n/README.md`.

## Gates

| Command | Exit |
|---|---|
| `make analyze` | 0 |
| `make test` (1302 tests) | 0 |
| `make boundaries` | 0 |
| `make format-check` | 0 |
| `flutter test test/shared/arb_completeness_test.dart` (4 tests) | 0 |
| `flutter test --reporter json` (1302 tests in 54 files, all successful) | 0 |
| `make -j6 --output-sync=target check` (final candidate, every gate in parallel; 1302 app tests, 1205 backend tests) | 0 |

## Findings

Round 1 (code-reviewer): P0 0, P1 1, P2 3.

- P1-1: the test log did not show that `arb_completeness_test.dart` ran. The strings themselves had no P0 or P1 finding.
- P2-2: the header "Đơn đang xử lý" will also stand above served and cancelled orders. **Deferred to the owner:** the card fixes this wording. A neutral choice would be, for example, "Đơn đã nhận". Best decided before `orders-split-restaurant-layout`.
- P2-3: the README mentioned "D10", which only has a meaning inside the card.
- P2-4: the README's "Wording status" section did not point to the later sections.

## Re-review 1

- P1-1 resolved with evidence, no code change: the test passes alone, and the JSON log of the full suite lists its 4 tests as successful. The text reporter leaves out lines when test files run in parallel.
- P2-3 and P2-4 fixed in the README.
- Result (code-reviewer): passed. P0 0, P1 0, P2 1 open (P2-2, deferred above).

No security review: only texts changed.

## Decisions made during the work

- **`ordersWaitingCountSemantics` is a plural message** in every language, like the existing `customerCart*` keys, so that "1 order" and "2 orders" read correctly. The Vietnamese text reads exactly as in the card.
- **The wording-status note was updated in the l10n README only.** `CLAUDE.md` has a similar note, but editing that file needs the owner's approval.
- **The reviewer was started with its model given in the call.** The first start failed because `.claude/agents/code-reviewer.md` says `model: haiku,` with a trailing comma. That file was not changed.

## Unverified (owner acceptance)

- The wording: `vi` is a draft; the other 9 languages are machine or agent drafts.
- No screen shows these texts yet.
