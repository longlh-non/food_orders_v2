---
task: menu-names-backend-translations
status: passed
p0: 0
p1: 0
---

# Security review: translated menu names

Gates: see `execute-menu-names-backend-translations.md`.

## Round 1 (P0 0, P1 1, P2 0)

- **No vulnerability found.** No request can write or influence a translation; the queries use bound parameters; control and text-direction characters are removed before display; one extra query per list request.
- **P1, integrity:** the seed differed from the accepted table for three names. **Fixed.**

## Re-review 2 (P0 0, P1 0, P2 0)

Fix confirmed. Note for the owner: "Nâu (Cà phê sữa)" is now "Vietnamese coffee", so a visitor who can't read Vietnamese isn't told that it contains milk.
