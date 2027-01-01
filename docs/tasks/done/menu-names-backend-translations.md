---
executor: task-executor
scopes: [backend, shared, docs]
workKinds: [backend, flutter, documentation]
blockedBy: [menu-names-translation-table]
securityReview: required
---

# Menu names: translations in the database and in the menu reply

Second of three cards. The design and decisions MI1 to MI8 are in `menu-names-translation-table`.

**Needs the owner's approval in this task:** edits to `CLAUDE.md` and to `.claude/skills/local-ops/SKILL.md`. No new dependency.

## Goal

`GET /menu` and `GET /toppings` carry the translations of each name, and the shared models can return a name in a given language. Nothing looks different to a user yet.

## 1. Contract first (`CLAUDE.md`)

Following invariant 3, change the API table before the code, all in this task.

- Each object of `GET /menu` and `GET /toppings`, and the replies of `PATCH /menu/{id}` and `POST /menu`, gains `nameTranslations`: an object from language code to text, e.g. `{"en": "Iced tea"}`. Always present, `{}` when there are none, never contains `vi`. `name` stays the Vietnamese name.
- It is read-only: the `PATCH` and `POST` bodies are unchanged, so sending it is still 400.
- `POST /orders` is unchanged: orders store the Vietnamese `name`.
- Under "Storage": the new table and schema step 15. Add a deploy note: dated backup, backend, then apps. Mixed versions are harmless: an old app ignores the field, a new app without it shows Vietnamese, and an old backend ignores the table. If step 14 hasn't run on that database, both steps run together and step 14's rollback rules apply.

## 2. Database (`backend/lib/database.dart`)

Step 15, in one transaction like the others; shipped steps stay untouched:

```sql
CREATE TABLE menu_name_translations (
  name_vi TEXT NOT NULL CHECK (typeof(name_vi) = 'text' AND name_vi <> ''),
  locale  TEXT NOT NULL CHECK (locale GLOB '[a-z][a-z]' AND locale <> 'vi'),
  text    TEXT NOT NULL CHECK (typeof(text) = 'text' AND length(text) BETWEEN 1 AND 100),
  PRIMARY KEY (name_vi, locale)
)
```

- The same step inserts the accepted table from `docs/menu-name-translations.md`, from a constant in its own file (e.g. `backend/lib/menu_name_translations_seed.dart`). It doesn't look at or change `menu_items` or `toppings`.
- No list of the 10 languages in the backend, so adding a language later needs no schema change.
- The step runs once, so later corrections are made with `sqlite3`.

## 3. API (`backend/lib/menu_api.dart`)

- Match on the exact stored `name`. For the two lists, read the translations once per request, not once per item. Read on every request, like the menu, so an edit shows without a restart.
- The table is edited by hand, so skip any text that is blank after trimming, over 100 UTF-16 units, or has a control character. Skip that one entry; never fail the reply.

## 4. Shared models (`MenuItem`, `Topping`)

- Add `nameTranslations` (default `const {}`) and `String nameFor(String languageCode)`: the translation, or `name` when there is none.
- Parsing is lenient, unlike the other fields, because a bad translation must not stop customers ordering: a missing or non-object value means `{}`; an entry whose value isn't a string, is over 100 UTF-16 units, or is empty after `displayText` is skipped. It never throws. Every kept text goes through `displayText`.
- Equality stays by id.

## 5. How the owner edits translations

- `docs/runbook-local.md`: a short section after 3a, plus a one-line pointer in the `local-ops` skill's "Editing the menu". Include commands to:
  - add or correct one, taking the name from the item so it can't be mistyped: `INSERT OR REPLACE INTO menu_name_translations (name_vi, locale, text) SELECT name, 'en', 'Chicken sticky rice' FROM menu_items WHERE id = 'xoi-ga'` (and the `toppings` version);
  - list items and toppings with fewer than 9 translations, which also exposes a wrong code such as `jp` for `ja`;
  - delete one.
- Say that renaming an item drops its translations until they are added under the new name.
- `docs/deploy.md`: where it states the expected `user_version` after a release, add that this release gives 15.

## Tests

Backend:
- a fresh database reaches version 15; a version 14 database keeps its menu, toppings and orders unchanged; a failing step rolls back to 14;
- every seed row passes the API's text rules, and every seeded name has the same set of 9 languages;
- a seeded item and topping return their translations; a renamed item returns `{}`; a new item returns `{}`, then its translation once a row is added, without a restart;
- blank, too long and control-character texts are skipped while the rest of the menu loads;
- `PATCH` and `POST` replies carry the field; sending it is 400;
- an order for a translated item is stored with the Vietnamese name.

Existing tests that expect version 14 or the exact menu shape are updated, not loosened.

Flutter: `nameFor` with a translation, without one and with `vi`; a missing field, a non-object, and mixed good and bad entries; direction and control characters removed.

## Non-goals

No customer screen changes, no staff form or write route (MI4), no descriptions (MI6), no change to orders, exports or reports.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Contract, backend and models agree; the change only adds a field | tests, `execute` and `security` reviews |
| The seed equals the accepted table | reviewer compares the two files |
| A bad or missing translation never breaks the menu | the lenient-parsing tests on both sides |
| Orders stay Vietnamese | the order test |
| All gates pass | `make check`, exit code 0 in the review report |
| Step 15 works on the real database, and the runbook commands work | owner, after a dated backup; unverified until then |
