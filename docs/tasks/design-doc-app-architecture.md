---
executor: task-executor
scopes: [docs]
workKinds: [documentation]
blockedBy: [design-doc-system-overview]
---

# Design doc 2/4: how the two Flutter apps are built (boundaries, state, languages)

Planned 2026-12-04. This is the second of four doc cards; see `design-doc-system-overview` for the set and for the open decisions DD-1 to DD-4 (file location, diagram format, language, "as of" stamp). Use the answers recorded there. It writes `docs/design/02-app-architecture.md`, or the DD-1 equivalent, and adds its line to the index if card 1 left a placeholder.

**Docs only.** Never edit `CLAUDE.md`, any other doc, or code.

**No security review.** The doc describes app structure. The security-relevant parts (the staff gate and session, the payment routes, the accepted risks) belong to card 3, `design-doc-backend-architecture`, and card 4, `design-doc-tradeoffs`. Here they are named in one line each with a link. If the executor finds itself describing how the session token is stored or checked beyond the one-line pointer, that part belongs in card 3. If such text is still added here, the reviewer asks for `securityReview`.

## Sources

- `CLAUDE.md`: Layout, Languages, Notifications (both sides and the chime caveat), "Architecture invariants" 1 to 6, the State management line, Dependencies.
- `.claude/memories/shared-module-boundary.md`.
- The `make boundaries` target in `Makefile`, and the script it calls under `tool/`. Read it to describe what it checks; never edit it.
- `pubspec.yaml`: the real dependency list. Name only what is there.
- Customer: `lib/customer/main.dart`, `state/cart.dart`, `state/menu_state.dart`, `state/my_orders.dart`, `pages/*.dart`, `api/payment_client.dart`, `static_transfer_note.dart`, `download/*`, `clipboard/*`.
- Restaurant: `lib/restaurant/main.dart`, `pages/orders_page.dart`, `pages/order_status_dialogs.dart`, `pages/staff_action.dart`, `widgets/staff_login_gate.dart`, `state/staff_session_controller.dart`, `state/staff_session_storage*.dart`, `state/staff_credentials.dart`, `state/menu_admin_state.dart`, `api/*.dart`, `download/*`.
- Shared: `lib/shared/api/order_api_client.dart`, `api/order_repository.dart`, `models/*.dart`, `money.dart`, `chime*.dart`, `locale_controller.dart`, `locale_storage*.dart`, `l10n.dart`, `localized_labels.dart`, `widgets/language_picker.dart`, `theme.dart`, `l10n/README.md`.
- `lib/dev/demo.dart`, `l10n.yaml`, `test/shared/arb_completeness_test.dart`.
- `docs/journey.md` steps 2 and 3 (history only; the code wins).

## Goal

A reader new to Flutter understands how the front end is put together and why it stays simple. The doc covers:

- which folder may import which;
- how a screen learns that data changed (`ChangeNotifier` and `ListenableBuilder`, explained in plain words with one small real example from the code);
- what each state object owns;
- how languages work.

## Requirements

1. **Boundaries:**
   - invariants 1 to 6 in plain words, each with the reason given in `CLAUDE.md` or the memory file;
   - an import diagram: customer to shared, restaurant to shared, and `dev` to both, with no arrows the other way;
   - what `make boundaries` actually checks, read from the script;
   - the "move to shared only when both apps need it today" rule;
   - the conditional-import pattern (`chime.dart` / `_stub` / `_web`, and the same for locale storage, session storage, download and clipboard) and why it exists: `flutter test` runs on the Dart VM, where `package:web` doesn't compile.
2. **State management.** Give a table of every `ChangeNotifier` (or singleton) in `lib/`, with its file, what it holds, who listens and how it is started (for example `MenuState` started in `customer/main.dart`, `OrderRepository.instance.init()`, `LocaleController.init()` before `runApp`). Get the list from the code (`grep -rn "extends ChangeNotifier\|with ChangeNotifier" lib/`), not from memory. Explain in plain words what a `ListenableBuilder` rebuild is, and that there is no Provider, Riverpod or Bloc. The reasoning for that choice belongs to card 4; here, one line and a link.
3. **Data flow in the apps.** Use two short diagrams, one per app:
   - customer: menu load, cart, `POST /orders`, `MyOrders` tracking ids, the banner and SnackBars, the payment pages (the static QR page, and the old `payment_qr_page.dart` for stored `bank_transfer` orders);
   - restaurant: the login gate and stored session, the orders list from `GET /orders` plus the stream, the chime and SnackBar rules, the badge count, the staff actions (status picker, confirm, switch to cash, cancel), the menu editor and the export dialog.

   Describe only what the code does today.
4. **Languages (l10n):**
   - the 10 locales and their order (`LocaleController.supported`);
   - ARB files and `flutter gen-l10n` producing generated files that are checked in;
   - `localStorage` key `food_orders_locale`, kept separately per site;
   - `MaterialApp` inside a `ListenableBuilder`;
   - `onGenerateTitle`;
   - prices are always `formatVnd`;
   - what is **not** translated (backend text, menu names, `web/index.html` and `manifest.json`);
   - the wording status: 8 languages machine-translated and unverified, `en` partly redrafted.

   Link `lib/shared/l10n/README.md` for the how-to.
5. **Browser storage used by the apps:** one small table of every `localStorage` key the code uses today, with the key, the site and what it holds (`food_orders_locale`; `food_orders_staff_session` on the restaurant site, described only as "the staff session token, see `03-backend-architecture.md`"). Get it from the code with `grep -rn "food_orders_" lib/`. A key that is only in the planned contract (`food_orders_customer_orders`) goes under "Planned".
6. **Dev-only split view:** what `lib/dev/demo.dart` is for, and that it is the only file allowed to import both apps.
7. **Planned, kept separate:** a "Planned, not in the code yet" box with the app-side changes of the public-site work. It covers the customer keeping its order keys and loading its own orders, the restaurant feed starting with the session, and the cart's new 409, 429 and 503 answers. It links `order-privacy-*`, `public-site-customer-cart-errors` and `public-site-l10n-strings` through the card map in `public-site-contract.md`. Before writing, check `docs/tasks/done/` and the code; describe anything that has shipped as shipped.
8. **"Checked against:" footer** on every section, as in card 1.

## Accuracy rule

As in card 1: the code at execution time decides. `CLAUDE.md` text that falls under its "Contract ahead of code" note is planned until the code shows it. Nothing invented. Anything about browsers or phones that no agent can check (chime sound, the picker on real phones, glyph rendering) says "unverified".

## Non-goals

- The backend (card 3) and the trade-offs (card 4).
- A Flutter tutorial beyond what is needed to read this codebase.
- Any change to code or other docs.
- A PDF.

## Tests

None (docs).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Every claim traces to a named file. The `ChangeNotifier` table and the storage-key table match a `grep` of `lib/` | `code-reviewer` (review, re-running the two `grep`s) |
| The planned app changes are marked and not described as current | `code-reviewer` (review) |
| No security detail beyond the one-line pointers. Otherwise `securityReview` is added and run | `code-reviewer` (review) |
| Diagrams follow DD-2 (fenced, at most 100 columns, no tabs) | reviewer |
| Diagrams read correctly in the owner's viewer | owner acceptance, "unverified" until done |
| Only the doc file (and the index line) and this card changed | `git diff --stat`, `git status --short` |
| `make format-check` exit 0; `make check` exit code recorded | gates. Same known pre-existing `make analyze` failure as in card 1 (exit 2, 37 infos with the local Flutter 3.50.1, as of 2026-12-04). Record the exit code and the count, and confirm no Dart file is in the diff |

## Environment limits

Agents can't run a browser or look at a rendered page.
