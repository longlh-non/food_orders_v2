---
executor: task-executor
scopes: [docs]
workKinds: [documentation, planning]
blockedBy: []
---

# Menu names in 10 languages: the decisions and the translation table for the owner

First of three cards: this one, then `menu-names-backend-translations`, then `menu-names-customer-display`.

## Source

Owner request, 2026-12-31: "translate all items in multiple languages as app languages so they can be matched when the user choose the language".

## Goal

One document the owner can read and correct: every menu item and topping name in all 10 app languages. The accepted table is what the next card puts in the database. No code changes here.

## The design the other two cards follow

Menu names live in the database, and staff can add items at any time. Two ways were compared:

| | A. In the database (recommended) | B. In the app's code |
|---|---|---|
| New item, or a corrected translation | add or fix it in the database; it shows on the next menu load | needs a new app release |
| Cost | a new table, one extra field in the menu reply, a security review | less work, no server change |
| Fit | the menu stays in one place | a second menu list inside the app, which the project avoids today |

**A, in its smallest form: a small dictionary table keyed by the Vietnamese name**, not by item id. For example "Trà đá" + `en` gives "Iced tea". Consequences:

- A renamed item no longer matches its old translation, so it shows its new Vietnamese name until someone adds a translation. A wrong, outdated translation can't appear.
- If the owner has already renamed or deleted an item, its prepared translation is simply unused.
- Correcting even one accent in a Vietnamese name also drops its translations until they are entered again under the new name. That is the price of the rule above.
- One Vietnamese name has one translation everywhere it is used.

## Decided

All answered by the owner on 2026-12-31. Add one line for each to `docs/decisions.md`.

| Id | Question | Answer |
|---|---|---|
| MI1 | Database (A) or app code (B)? | A, the dictionary table |
| MI2 | What stays Vietnamese? | Orders, the kitchen screen, CSV and Excel files, and the bank transfer note. Staff match payments and cook from these. |
| MI3 | Do customers also see the Vietnamese name under the translated one? | Yes, but only when it differs from the name above it, so nothing appears twice |
| MI3a | On which screens? | Everywhere the customer sees a menu name: menu tiles, dish dialog, cart and confirmation screen |
| MI4 | How are translations for a new item entered? | With `sqlite3` commands for now; until then the item shows in Vietnamese. A staff form can be a later card. |
| MI5 | Restaurant app's menu editor? | Stays Vietnamese |
| MI6 | Translate descriptions too? | No. The customer app doesn't show them (decision TILE1). |
| MI7 | Translate the meaning, or keep the Vietnamese dish name? | The meaning ("Sticky rice with pork"); keep brand names (Lavie; Bò húc is Red Bull) |
| MI8 | Ship languages nobody fluent has checked? | Yes, marked unverified, as for the app's other texts (LANG5). See the ingredient risk below. |

## Requirements

1. **Item list.** Start from `seedMenu` (25 items) and `seedToppings` (5) in `backend/lib/database.dart`. The live menu may differ and agents can't see it, so ask the owner to paste the output of this read-only command, run against the live database (path per `docs/deploy.md` on a server):

   ```bash
   sqlite3 -readonly backend/data/orders.db "SELECT name FROM menu_items UNION SELECT name FROM toppings"
   ```

   Add any name that isn't in the seed. If the owner doesn't supply it, use the seed only and say so in the document.
2. **Write `docs/menu-name-translations.md`:** one row per distinct Vietnamese name, copied exactly, and one column per language: `vi`, `en`, `de`, `es`, `fr`, `ru`, `lo`, `ja`, `zh`, `ko`. Split it into two or three tables (each repeating the `vi` column) if one is too wide to read. Add a status line: agent drafts, unverified, date.
3. **Text rules:** 1 to 100 UTF-16 units, no line breaks or control characters. Aim for about 30 characters, because a menu tile is narrow, and keep the words that tell similar dishes apart. Toppings read as an extra ("Extra ..."). Use the same word for the same ingredient in every row. Don't put the Vietnamese name inside a translation: the app shows it separately (MI3).
4. **"Please check" list** for names whose meaning isn't certain, each with the English meaning assumed. At least: chả, ruốc, ngải cứu, "Lạp xưởng nướng đá", "Lavie thêm khoáng", "Đen", "Nâu (Cà phê sữa)", "Trà quất".
5. **Ingredient risk, stated in the document:** a wrong word can hide an ingredient (pork, egg, beef) from someone with an allergy or a religious diet. The owner confirms the ingredients using the English column; other languages need a fluent reader.

## How the owner reviews

Read the Vietnamese and English columns and the "Please check" list, and correct them in the file or in chat. After an English correction, the executor updates the other languages of that row to match. Languages nobody has checked stay "unverified".

## Non-goals

No code, ARB file, `CLAUDE.md` or database change.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Every seed name, plus every extra name the owner supplied, has a non-empty text in all 9 other languages | reviewer compares the table with `database.dart` and the owner's list |
| `vi` values match the source exactly, accents included | reviewer |
| Text rules hold, and the check list and ingredient warning are present | reviewer |
| Decisions recorded in `docs/decisions.md` | reviewer |
| Table accepted | owner; the card stays active until then |
| Translations are correct in each language | unverified unless a fluent reader confirms |
