---
task: menu-names-backend-translations
status: passed
p0: 0
p1: 0
---

# Review: translated menu names in the database and the API

## Gates

| Command | Exit code | When |
|---|---|---|
| `make -j6 --output-sync=target check` | 0 (1524 app tests, 1249 backend tests) | before the owner's last three names |
| `make -j6 --output-sync=target check` | 0 (1549 app tests, 1250 backend tests) | after round 1's fixes |
| A script comparing what step 15 stores with `docs/menu-name-translations.md` | 0: 288 rows, identical | after round 1's fixes |

Also run: step 15 on copies of the local databases at versions 13 and 14 (both reached 15, same orders and menu), and every command of runbook 3c on a copy.

## Round 1 (code-reviewer: P0 0, P1 3, P2 11)

- **P1-1, three names in the seed had the old wording** (Lavie thêm khoáng, Đen, Nâu): the seed was generated just before the document was updated. **Fixed:** generated again and compared by script.
- **P1-2, the "failed step" test failed before any insert,** so it proved nothing. **Fixed:** the seed can be passed to `migrate` in tests, and the test fails on the second insert. Without the `ROLLBACK` the test fails.
- **P1-3, no full gate run after the names changed. Done.**
- **P2, fixed:** tests for a new item and the 100-unit limit, a `vi` key from the server is ignored, notes in the runbook and `docs/deploy.md`, the rollback rule in `CLAUDE.md`.

## Re-review 2 (P0 0, P1 0, P2 4)

All three P1 confirmed fixed.

## Deferred (P2)

- The API passes on a translation made only of invisible characters; the app drops it. Only someone with database access can enter one.
- `docs/deploy.md`: the version check sits under a heading about older schema steps.

## Decisions made during the work

- **The runbook section is 3c, after 3b,** to keep the numbers in order (the card said after 3a).
- **The two new toppings' names are in the seed** although the toppings may not exist yet; unused until then.
- **`migrate` has an optional parameter** for the seed, used by tests only.

## Unverified

- Step 15 on the server's database, and whether the live menu's names match (others show in Vietnamese).
- The 8 languages other than English.
