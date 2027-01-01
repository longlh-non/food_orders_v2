---
task: menu-names-translation-table
status: passed
p0: 0
p1: 0
---

# Review: menu names in 10 languages

The owner answered the open questions in the file on 2027-01-01 and asked for the other languages to follow. That accepts the table; the texts were updated to match.

## Gates

| Command | Exit code |
|---|---|
| `make -j6 --output-sync=target check` | 0 (1515 app tests, 1240 backend tests) |
| A script comparing the table with `database.dart` and the local database (read-only) | 0: all 30 seed names present and identical, 9 translations each, at most 100 units, no control characters, no two dishes with the same text in a language |

Only documentation changed. The script was run again after the corrections below.

## Findings (code-reviewer: P0 0, P1 0, P2 9)

- **Fixed:** unclear words in Russian, Spanish, Korean, Chinese and Japanese; both server layouts for the command; MI3a has its own decision row; a list of doubtful words for a fluent reader; "trứng chần" added to the check list.
- **Not changed:** "Extra chinesische Wurst" in German. The adjective is correctly lower case there.

## Decisions made during the work

- **"Nước đóng chai" is "Bottled drink"**, not "water": it costs twice as much as Lavie and the name fits both.
- **The two new toppings are in the table** already, although they may not be in the live database yet.

## Unverified

- The live menu's names: the owner hasn't supplied them. A name that isn't in the table shows in Vietnamese.
- The 8 languages other than English need a fluent reader.
- Whether the soup powder of "Mì tôm" contains shrimp (asked, not answered).
