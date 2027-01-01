---
executor: task-executor
scopes: [backend, docs]
workKinds: [backend, documentation]
blockedBy: []
---

# Correct the noodle and coffee translations

First of two cards. The second, `menu-descriptions-display`, changes where these texts appear.

## Source

Owner request, 2027-01-01: "Keep Vietnamese name and add the translated description instead, [...] change "Instant noodels, poached egg" to "Instant noodels with poached egg", "Vietnamese coffee" keeps the same name but the description should say "Vietnamese coffee with condense milk"". The typos are corrected to "noodles" and "condensed".

## Owner decision before starting

**TD1: what is the "translated description"?**

| | A. The translation we already have (recommended, these cards) | B. A new, separate text |
|---|---|---|
| Customer sees for "Nâu (Cà phê sữa)" | **Nâu (Cà phê sữa)**, below it "Vietnamese coffee with condensed milk" | The Vietnamese name, the translated name "Vietnamese coffee", and a description "Vietnamese coffee with condensed milk" |
| Work | 12 corrected texts, then the display card | About 225 new texts (25 dishes and drinks in 9 languages), a new table or column, a new field in `GET /menu`, a security review, a still higher tile. About 2 more cards |

With B, the coffee texts below must not be used as written: "Vietnamese coffee" would stay the translated name. Both cards must then be rewritten. The noodle texts are right in both cases.

## Requirements

1. Change these 12 texts, and nothing else, in `backend/lib/menu_name_translations_seed.dart` and in the tables of `docs/menu-name-translations.md`:

   | Vietnamese name | Language | Now | New |
   |---|---|---|---|
   | Mì tôm trứng chần | en | Instant noodles, poached egg | Instant noodles with poached egg |
   | Mì tôm trứng chần | fr | Nouilles instantanées, œuf poché | Nouilles instantanées à l'œuf poché |
   | Mì tôm trứng ốp | fr | Nouilles instantanées, œuf au plat | Nouilles instantanées à l'œuf au plat |
   | Nâu (Cà phê sữa) | en | Vietnamese coffee | Vietnamese coffee with condensed milk |
   | Nâu (Cà phê sữa) | de | Vietnamesischer Kaffee | Vietnamesischer Kaffee mit Kondensmilch |
   | Nâu (Cà phê sữa) | es | Café vietnamita | Café vietnamita con leche condensada |
   | Nâu (Cà phê sữa) | fr | Café vietnamien | Café vietnamien au lait concentré |
   | Nâu (Cà phê sữa) | ru | Вьетнамский кофе | Вьетнамский кофе со сгущённым молоком |
   | Nâu (Cà phê sữa) | lo | ກາເຟຫວຽດນາມ | ກາເຟຫວຽດນາມໃສ່ນົມຂຸ້ນ |
   | Nâu (Cà phê sữa) | ja | ベトナムコーヒー | コンデンスミルク入りベトナムコーヒー |
   | Nâu (Cà phê sữa) | zh | 越南咖啡 | 越南炼乳咖啡 |
   | Nâu (Cà phê sữa) | ko | 베트남 커피 | 연유를 넣은 베트남 커피 |

   The two English texts are the owner's. The French noodle texts follow "Riz gluant à l'œuf au plat", already in the list. **All texts but the English ones are unverified drafts.**

   No other noodle text uses the comma form (all 9 languages checked). The Russian "Lavie, вода без газа с минералами" has a comma after a brand name, which is a different thing, and stays.

2. In the same document:
   - "The owner's answers": the row for "Nâu (Cà phê sữa)" says "Vietnamese coffee with condensed milk" and no longer says that the milk isn't mentioned.
   - "For a fluent reader": add the Lao ນົມຂຸ້ນ (condensed milk) to the Lao words.
3. In `docs/decisions.md`, add rows for TD1 and for the new wording, saying that the second replaces "Vietnamese coffee" in the 2027-01-01 row. Leave the old row as it is.

## The seed may be edited only while step 15 has not shipped

`CLAUDE.md` forbids editing a shipped schema step. On 2027-01-01 step 15 was not committed, pushed or deployed. **Check again before starting:** the seed file must still be untracked (`git status`), and the owner must say that step 15 has not run on the server.

- **Still true:** edit the seed. No step 16.
- **No longer true:** stop and tell the owner. The fix is then the command below on the live database after a dated backup, not a new schema step.

The local database already ran step 15, which never runs twice, so it keeps the old texts. Give the owner this command (or use it on a copy for testing). It needs no restart:

```bash
sqlite3 backend/data/orders.db ".backup backend/data/orders.$(date +%F-%H%M).db"
sqlite3 backend/data/orders.db <<'SQL'
BEGIN;
INSERT OR REPLACE INTO menu_name_translations (name_vi, locale, text) VALUES
  ('Mì tôm trứng chần', 'en', 'Instant noodles with poached egg'),
  ('Mì tôm trứng chần', 'fr', 'Nouilles instantanées à l''œuf poché'),
  ('Mì tôm trứng ốp', 'fr', 'Nouilles instantanées à l''œuf au plat'),
  ('Nâu (Cà phê sữa)', 'en', 'Vietnamese coffee with condensed milk'),
  ('Nâu (Cà phê sữa)', 'de', 'Vietnamesischer Kaffee mit Kondensmilch'),
  ('Nâu (Cà phê sữa)', 'es', 'Café vietnamita con leche condensada'),
  ('Nâu (Cà phê sữa)', 'fr', 'Café vietnamien au lait concentré'),
  ('Nâu (Cà phê sữa)', 'ru', 'Вьетнамский кофе со сгущённым молоком'),
  ('Nâu (Cà phê sữa)', 'lo', 'ກາເຟຫວຽດນາມໃສ່ນົມຂຸ້ນ'),
  ('Nâu (Cà phê sữa)', 'ja', 'コンデンスミルク入りベトナムコーヒー'),
  ('Nâu (Cà phê sữa)', 'zh', '越南炼乳咖啡'),
  ('Nâu (Cà phê sữa)', 'ko', '연유를 넣은 베트남 커피');
COMMIT;
SQL
```

## Non-goals

No change to `database.dart`, the API, the app, the Vietnamese names or the other 276 texts. No new field: the texts stay in `nameTranslations`.

## Tests

No new test. `backend/test/menu_name_translations_test.dart` already checks that every name has all 9 languages, that the table accepts every text (100 characters at most), and that the API returns the seed. No existing test contains one of the 12 old texts, so none should need a change.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Exactly the 12 texts changed | reviewer, from the before and after of both files |
| Seed and document are identical, 288 rows | a script that compares them; its exit code goes in the review report |
| The command gives the same 12 texts as the seed | executor runs it on a copy that already had step 15, then compares the table with the seed |
| The seed condition was checked | the review report says how |
| All gates pass | `make check`, exit code 0 in the review report |
| The 8 languages other than English are right | a fluent reader; unverified until then |

No security review: only fixed texts change, not the API, its JSON or the schema. No `CLAUDE.md` or `.claude/` edit.
