---
task: menu-descriptions-texts
status: passed
p0: 0
p1: 0
---

# Review: noodle and coffee translations

## Gates

| Command | Exit code |
|---|---|
| `make -j6 --output-sync=target check` | 0 (1557 app tests, 1250 backend tests), on the final version of both cards |
| A script comparing the seed with `docs/menu-name-translations.md` | 0: 288 rows, identical |
| The card's SQL on a database copy with the old texts, then compared with the seed | 0: identical |

Step 15 was not committed, pushed or deployed when the seed was edited (the file was untracked), so no step 16 is needed.

## Findings (code-reviewer: P0 0, P1 1, P2 1)

- **P1-1, `database.dart` and a backend test differ although the card changes neither. Not from this card:** they are review fixes of `menu-names-backend-translations`, which the older comparison base still showed. The reviewer accepted this in round 2 (P0 0, P1 0, P2 0).

## Decisions made during the work

- **TD1 is A** (the existing translation is the description). The owner asked to run the cards at once.

## Unverified

- The 8 languages other than English, above all the Lao word for condensed milk.
