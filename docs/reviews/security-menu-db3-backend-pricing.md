---
task: menu-db3-backend-pricing
status: passed
p0: 0
p1: 0
---

# Security review: menu-db3-backend-pricing

Gates: see `docs/reviews/execute-menu-db3-backend-pricing.md`.

## Result: P0 0, P1 0, no findings

No client price or name can reach storage, the reply, the stream, the QR amount or the reports:

- Every stored line is built from scratch from the database row. Only `quantity` comes from the client, validated 1 to 100.
- Every lookup is parameterised, with exact matches. Item ids and topping ids are looked up in separate tables, so they can't collide.
- The 409 and 400 bodies are fixed texts and echo nothing.
- The lookup cost is bounded: at most 50 item lookups and 500 topping lookups, cached, on point reads.
- In-process races are impossible: the server is a single isolate, and nothing awaits between the lookup and the insert.

## Optional hardening (not required)

- Do the menu lookups inside the `_atomically` transaction. Then even an out-of-process `sqlite3` write can't land between the lookup and the insert. This needs owner access anyway, so it is not an attack path.
- A menu price above 1,000,000 set by hand can make a QR amount longer than EMVCo's 13 characters. This is owner data only; a later card could clamp it or refuse to build the QR.
