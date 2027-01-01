---
executor: task-executor
scopes: [customer, shared, docs]
workKinds: [flutter, quality-gate, documentation]
blockedBy: []
---

# Ask for the language on the first visit to the customer site

## Source

Owner request, 2026-12-31, verbatim: "If the first time user access to the website, ask them to choose the language they want, default will be Vietnamese".

No `securityReview`: no endpoint, parsing, dependency or network change; it reuses the `food_orders_locale` value already in `localStorage`.

## Owner decisions

**Answered 2026-12-31:** FV1 = customer site only. FV2 = one tap chooses and closes. FV4 = it can be closed by tapping outside, which keeps Vietnamese. FV3 follows the request itself (default Vietnamese). All match the defaults, so the design below stands, and nothing is left open.

**Approved 2026-12-31, for this task only:** adding the one `CLAUDE.md` sentence quoted under "Documentation", and nothing else in that file.

| # | Question | Default used here | If the owner says otherwise |
|---|---|---|---|
| FV1 | Customer site only, or the restaurant site too? | Customer only: staff already have the globe button on the login and orders pages | Put the widget in `lib/shared/widgets/` and wrap `OrdersPage` too. The staff login gate hides the home page, so staff would be asked after signing in |
| FV2 | One tap chooses and closes, or select and then confirm? | One tap: fewer steps, and the globe button corrects a wrong tap | Rows only mark the choice; add a confirm button (its text then needs a decision, since no language is known yet) |
| FV3 | Suggest the browser's own language instead? | No: the owner said Vietnamese is the default | Preselect the browser language when supported; needs web-only code and its own tests |
| FV4 | Can it be closed by tapping outside (also Escape, browser back)? | Yes; that keeps Vietnamese and counts as an answer | `barrierDismissible: false`, and block back with `PopScope` |

## Goal

A browser with no saved language opens the customer site and sees a small dialog listing the 10 languages, with Vietnamese marked as the current one. The menu keeps loading behind it. Once answered or closed, it isn't shown again in that browser.

"First time" means **no valid language saved in this browser**. So a private window, cleared storage or another phone asks again, and an existing customer who never used the globe button is asked once.

Non-goals: restaurant app and demo view, cookies, any backend change, translating menu items, redesigning the globe menu.

## Design

1. **`lib/shared/locale_controller.dart`**: add a getter `needsChoice`.
   - It is `false` until `init()` runs; `init()` sets it to `true` when the stored value is missing or not a supported language, otherwise `false`.
   - `setLocale` with a supported language sets it to `false`, also when the language is unchanged or the browser refuses the save. That is why blocked storage asks once per page load and never loops.
   - Starting as `false` keeps existing tests unaffected: they pump `CustomerApp` or `MenuPage` without calling `init()`.
2. **`lib/shared/widgets/language_picker.dart`**: make `_nativeNames` public (`languageNativeNames`) so both places share one list. No other change to the globe menu.
3. **New `lib/customer/widgets/first_visit_language_prompt.dart`**: a small `StatefulWidget` with a `child` and an optional `controller` (tests; default `LocaleController.instance`).
   - In `initState` it schedules one post-frame callback; if still mounted and `needsChoice`, it calls `showDialog`. It adds no listener.
   - A row tap calls `setLocale` and closes the dialog. After `showDialog` returns, if `needsChoice` is still true (closed without a pick), it calls `setLocale(controller.locale)`, which saves `vi`.
4. **`lib/customer/main.dart`**: wrap the home page: `home: const FirstVisitLanguagePrompt(child: MenuPage())`. Not inside `MenuPage`, so page tests and the demo don't get it.

The dialog:

- A `SimpleDialog` with a globe icon and the fixed title "Chọn ngôn ngữ / Choose your language". The title is a constant, not an ARB string: it must read the same before any language is known. **No new ARB keys.**
- One `ListTile` per `LocaleController.supported`, in that order, showing the native name. The current language has a check mark and `selected: true`, so screen readers announce it.
- Rows are at least 48 px high, and names wrap rather than being cut off. The list scrolls when it doesn't fit.

## Tests (written with the change)

`test/shared/locale_controller_test.dart`, with injected `readCode` / `writeCode`:

- `needsChoice` is false before `init()`; true after it for `null` and for `'xx'`; false for `'ja'` and for a stored `'vi'`.
- `setLocale(vi)` while already `vi` clears it and saves `vi`; an unsupported language leaves it true.

New `test/customer/first_visit_language_prompt_test.dart`. For a stored value or to record saves, pass a `LocaleController` with injected functions. For the whole `CustomerApp`, call `LocaleController.instance.init()` first: the VM storage stub returns `null`, so this is a first visit. Reset with `setLocale(defaultLocale)` in `tearDown`.

- First visit: the dialog shows all 10 names, only Tiếng Việt selected (check the semantics too), with the menu page built behind it.
- Stored language: no dialog.
- Picking Français saves `fr` and closes the dialog; in `CustomerApp` the menu page turns French.
- Tapping Tiếng Việt, tapping outside, and Escape each save `vi` and close it.
- Second start (a new controller on the same fake storage, a freshly pumped tree): no dialog.
- Blocked storage (reads `null`, writes do nothing): asked once; not again after a rebuild or a language change; asked again by a new controller.
- 360 x 640 with text scale 2.0: no exception, 한국어 can be scrolled to and tapped, and each row is at least 48 px high.

## Documentation

- **`CLAUDE.md`, "Languages": approved by the owner on 2026-12-31 for this task.** Add exactly this sentence for the "Stored per browser" bullet: "On the customer site, a browser with no valid stored language is asked once to choose (`FirstVisitLanguagePrompt`, Vietnamese preselected); closing the question saves `vi`."
- `docs/decisions.md`: one line for each FV decision the owner makes.
- `docs/runbook-local.md`: add the owner checks below.

## Acceptance

| Criterion | Verified by |
|---|---|
| Asked on a first visit only; a pick or a close is saved | tests above |
| Blocked storage never loops | test above |
| Usable at 360 px with text x2.0, 48 px rows, selected state announced | tests above |
| Existing tests pass without edits to work around the dialog | `make test` |
| One list of native names in `lib/` | review |
| Everything green | `make check` exits 0 |

Owner acceptance in a real browser and phone (agents can't check; "unverified" until done):

- In a private window: the question appears, a pick survives a reload, and it isn't asked again.
- The browser back button closes the question and keeps Vietnamese.
- Lao, Russian, Japanese, Chinese and Korean names draw correctly. Web fonts load on demand, so names may show as boxes briefly. Every first visit now shows these scripts, so check the delay on mobile data.
- A screen reader reads the title and the selected language.
