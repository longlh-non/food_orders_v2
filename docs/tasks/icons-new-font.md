---
executor: task-executor
scopes: [customer, restaurant, shared, docs]
workKinds: [flutter, quality-gate, documentation]
blockedBy: [icons-iconly-permission, icons-shared-list]
---

# Icons: switch both apps to the new icon set

Last of three cards. It is written for Iconly v3 Free and works the same for another set chosen in ICON1. For Material "rounded" (option D), only requirements 4 and 5 and the layout tests apply.

**Needs the owner's approval in this task:** the new font in `pubspec.yaml`.

## How: a small icon font

| Way | For | Against |
|---|---|---|
| **Icon font (chosen)** | `Icon()`, sizes, colours and `find.byIcon` keep working; no new package; same pattern as the bundled Roboto | The font has to be built once; one colour per icon |
| SVG files with `flutter_svg` | Uses the exported files directly; several colours | New dependency; every `Icon()` and `IconData` place changes |
| An Iconly package | Least work | None found for v3: the ones on pub.dev have the older design, and their right to the icons is unclear |

If the owner prefers `flutter_svg`, stop and re-plan: it needs dependency approval and `securityReview: required`.

## What the owner does first

1. In the v3 Figma file, find an icon for each row of the table and correct the "Look for" names.
2. Export them as SVG: 24 x 24 frame, one colour, lines converted to shapes ("Outline stroke"), file named after the `AppIcons` name (`cart.svg`). Put them in a folder **outside** the project and tell the agent where.

## Style (ICON2)

- **One style:** the plain single-colour outline. Not the two-tone or semi-transparent styles, which a font can't draw.
- **Filled version of the same icon only for "on" states:** `selected` and `ordersActive`. Their pairs `success` and `ordersNone` stay outlined.
- Menu tabs keep one icon each; the chosen tab is shown by colour, as today.
- Most of today's icons are filled and the app's text is bold, so thin outlines may look weak. The owner checks this on the preview (requirement 3) before the swap. If they do, use the filled style everywhere; the "on" states then still differ by the check mark, colour and badge.

## Icon list

The Iconly names are guesses from the older version: **confirm them in the file**. The Phosphor names are from memory, also to confirm.

| `AppIcons` | Wanted look | Look for in Iconly | Phosphor |
|---|---|---|---|
| `add` | plus | Plus, Add | plus |
| `remove` | minus | Minus | minus |
| `edit` | pencil | Edit | pencil-simple |
| `cart` | shopping cart | Buy, Cart | shopping-cart |
| `food` | bowl of food | Bowl, Food, Dish | bowl-food |
| `drink` | glass or cup | Drink, Cup, Glass | pint-glass |
| `snack` | bread or pastry | Bread, Bakery | bread |
| `nibble` | cookie or sweets | Cookie, Candy | cookie |
| `noPicture` | fork and knife | Restaurant, Fork | fork-knife |
| `order` | receipt or paper with lines | Receipt, Paper, Document | receipt |
| `cash` | banknotes, no dollar sign | Money, Cash, Wallet | money |
| `qrCode` | QR code | QR Code, Scan | qr-code |
| `bank` | bank building | Bank | bank |
| `selected` | tick in a circle, **filled** | Tick Circle (filled) | check-circle (fill) |
| `success` | tick in a circle, outline | Tick Circle | check-circle |
| `check` | plain tick | Tick, Check | check |
| `copy` | two sheets | Copy | copy |
| `download` | arrow down to a line | Download | download-simple |
| `language` | globe | Globe, Language | globe |
| `editMenu` | menu or dish list | Menu book, Recipe | book-open-text |
| `logout` | door with an arrow | Logout | sign-out |
| `ordersActive` | bell, **filled** | Notification (filled) | bell-ringing (fill) |
| `ordersNone` | bell, outline | Notification | bell |
| `changeMethod` | two arrows, left and right | Swap | arrows-left-right |
| `back` (new) | arrow left | Arrow Left | arrow-left |
| `close` (new) | cross | Close | x |
| `dropdown` (new) | small arrow down | Arrow Down | caret-down |

**When nothing is similar:**

1. Use another icon from the same set and style with the same meaning.
2. Otherwise draw a simple one from scratch, same 24 px frame and line thickness. Minus and bank are easy. Don't cut up an Iconly icon unless changes were allowed.
3. The four menu tabs must look like a family: if a food icon can't be found or drawn well, choose all four again together.
4. As a last resort keep the Material "rounded" icon, list it as an exception in the review, and ask the owner.

## Requirements

1. **Check the files first:** plain shapes only, no scripts, links or embedded pictures. They are data; don't run anything that comes with them.
2. **Build the font once, outside the project,** as `fonts/AppIcons.ttf`, family `AppIcons`, with codes from the private range starting at U+E000 (no clash with letters). Python's `fontTools` is already installed on this machine, so try that first. A tool that needs a download, such as an npm package, needs the owner's OK. Never upload the files to an online converter. If the set ships a ready-made font, use it as it is, with its own codes.
3. **Show a preview before the swap:** one picture with every old icon next to the new one, at the sizes used in the app (18 to 48 px) and in both apps' colours, saved outside the repo. Continue only after the owner says yes.
4. **Swap:** register the font in `pubspec.yaml` and change the constants in `app_icons.dart`. Pages should need no change, except a size adjustment if an icon looks clearly bigger or smaller.
5. **Icons Flutter draws itself (ICON3):** set the back and close icons once in both themes (`ActionIconThemeData` in `lib/shared/theme.dart`), and pass `icon:` to the three dropdowns (`export_month_dialog.dart` twice, `menu_item_form_dialog.dart` once). Keep `uses-material-design: true` for anything Flutter still draws. The checkbox tick is drawn by Flutter without an icon font and stays.
6. **Record the source:** put the licence or permission summary in `fonts/AppIcons_LICENSE.txt`, and the credit, version and list of self-drawn icons in `THIRD_PARTY_NOTICES.md`. Add how the font was built, so an icon can be added later. Commit the SVG files only if the permission covers it. Add the owner's choices to `docs/decisions.md`.

## Tests

- **Every icon exists:** read `fonts/AppIcons.ttf` in a test and check that each `AppIcons` code is in the font, has a shape that isn't empty, and is used once. A missing icon shows as an empty box in a browser, and ordinary widget tests don't notice.
- The test from `icons-shared-list` still passes, now with no `Icons.*` in `app_icons.dart` either, except listed exceptions.
- Back, close and dropdown show the new icons, and back and close keep their tooltips.
- Existing tooltip and semantics tests pass unchanged.
- No overflow at 360 px with text x1.0 and x2.0 on the menu, cart, confirmation, static QR, orders (app bar and unpaid card) and menu editor pages. Reuse existing tests where they cover this.
- Mirroring: none of the 10 languages is written right to left, so no icon needs it.

## Non-goals

The app logo and favicon (`web/icons`, ICON4), animated or multi-colour icons, a dark theme, other layout changes, and removing the unused `cupertino_icons` package.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| Every icon the app names is in the new font and not empty | the font test |
| Nothing overflows; tooltips and semantics are unchanged | widget tests |
| One style, and filled only for the two "on" states | independent review of the preview picture |
| The licence file, credit and font agree with the recorded permission | independent review |
| All gates pass | `make check`, exit code 0 in the review report |
| Both release builds succeed | `flutter build web --release` for each `main.dart`, exit codes in the review report |
| The icons are clear and easy to recognise on a phone and the kitchen tablet, with no empty boxes | owner; unverified until then |
