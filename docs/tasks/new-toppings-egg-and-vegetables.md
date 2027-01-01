---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: []
---

# Two new toppings: egg and vegetables, 5.000 VNĐ each

## Source

Owner request, 2026-12-31: Add toppings: "Thêm trứng trần" with price 5000đ and "Thêm rau (giá, cải, ngải cứu, ...) with price 5000đ.

Related: `add-food-dialog-amounts` and `menu-tile-white-space` come from the same request. This card can go live before or after them.

## Design: a database command, no code

Toppings live in the database table `toppings`, and the app reads them on every menu load. The owner adds two rows with one `sqlite3` command, as for any other topping (`local-ops` skill, "Editing the menu"). No release and no restart is needed.

The alternative was a schema step that adds the rows by itself when the backend starts. Not chosen: it can't be undone without a backup, it needs a release, and the project treats the live menu as the owner's data. The cost of the command is that a brand-new database doesn't get the two toppings, which is already true for every item added by hand. The starting list `seedToppings` stays as it is, because an already shipped step uses it.

So schema step 15 stays free for `menu-names-backend-translations`. If the owner prefers a schema step after all, this card must be rewritten first: whichever card merges first takes 15, the other takes the next number.

## Owner decisions

NT1 and NT2 answered on 2026-12-31. NT3 is the default, shown to the owner without objection.

| Id | Question | Decision |
|---|---|---|
| NT1 | "Trứng trần", as first written, or "trứng chần"? | "Thêm trứng chần", the usual spelling for a poached egg |
| NT2 | Vegetables: one topping, or a choice of vegetable? | One topping, shown exactly as "Thêm rau (giá, cải, ngải cứu, ...)"; the kitchen decides which |
| NT3 | Also sell the two on their own under "Ăn nhẹ"? | No |

**About the long name in NT2:** it appears on the kitchen card and in the transfer note. The note has 50 characters at most: "1 Xoi thit (Them rau (gia, cai, ngai cuu, ...))" just fits, and a longer dish name or a second topping gets cut. "Thêm rau" alone avoids that but doesn't say which vegetables.

## The commands (owner runs them)

First look, to be sure they aren't there already under another id, and make a dated backup:

```bash
sqlite3 backend/data/orders.db "SELECT id, name, price FROM toppings"
sqlite3 backend/data/orders.db ".backup backend/data/orders.$(date +%F-%H%M).db"
sqlite3 backend/data/orders.db "INSERT INTO toppings (id, name, price) VALUES ('trung-chan', 'Thêm trứng chần', 5000), ('rau', 'Thêm rau (giá, cải, ngải cứu, ...)', 5000)"
```

- An "UNIQUE constraint failed" error means one of the ids exists; then nothing was added. Look at the list again instead of forcing it.
- On the server the database path and the user differ: use the form in `docs/deploy.md` (the `UPDATE menu_items SET image` example, one for systemd and one for Docker), and its backup section.
- To undo: `DELETE FROM toppings WHERE id IN ('trung-chan', 'rau')`. Orders already placed keep their own copy.
- The new toppings appear at the end of the list, for every dish that takes toppings. A customer who already has the menu open sees them after a reload.

## Work for the executor

1. Record NT1 to NT3 in `docs/decisions.md`.
2. Hand the commands above to the owner. Don't run them.
3. If `docs/menu-name-translations.md` exists by then, add the two names in all 10 languages, marked unverified. If it doesn't, nothing to do: `menu-names-translation-table` asks the owner for the live list, which then includes them. If schema step 15 has already run on the live database, also give the owner the `INSERT` for `menu_name_translations`.

## Tests

None: no code changes. `backend/test/menu_api_test.dart` already covers reading toppings from the table.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Names match the owner's answers letter for letter, accents included | reviewer compares the commands with `docs/decisions.md` |
| No code, seed or schema change | reviewer, from the diff |
| Both toppings show with 5.000 VNĐ in the dish dialog, and an order with both reaches the kitchen screen | owner, on the live site; unverified until then |
