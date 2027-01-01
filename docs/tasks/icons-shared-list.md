---
executor: task-executor
scopes: [customer, restaurant, shared]
workKinds: [flutter, quality-gate]
blockedBy: []
---

# Icons: name every icon in one shared file (no visual change)

Second of three cards. It uses today's Material icons, so it needs no licence answer and may run before `icons-iconly-permission` is finished.

**Merge first:** `feat/first-visit-language` (it adds a file with icons), PR #11 and PR #12 (both edit `orders_page.dart`). Don't run at the same time as `menu-names-customer-display` (same `menu_page.dart` and `cart_page.dart`); either may go first.

## Is it worth it?

Yes, if the icons are going to change, whichever set is chosen. A custom icon font needs a file of constants anyway; this card creates that file early. The replacement then changes one list instead of 10 files and their tests, and is just as easy to undo. If the owner drops the icon change, skip this card: tidiness alone doesn't justify it.

It is one file of constants: no wrapper widget, no theme layer, no switch between sets. Some icons are used by one app only. They still belong in `lib/shared/`, because both apps need the one icon set (invariant 2).

## Requirements

1. Add `lib/shared/app_icons.dart`: a class `AppIcons` with one `static const IconData` per row below, pointing at the current `Icons.*`. Constants only, so release builds can still drop unused icons from the font.
2. Replace every `Icons.*` in the rest of `lib/`. Search again first; this list is from 2026-12-31 (24 icons).
3. Change nothing else: `Icon()`, sizes, colours, tooltips, semantics and layout stay as they are.
4. Tests look for `AppIcons.*` instead of `Icons.*` (7 test files today).

| `AppIcons` name | Today (`Icons.`) | Where |
|---|---|---|
| `add` | `add` | menu "+", cart, menu editor |
| `remove` | `remove` | cart, one fewer |
| `edit` | `edit` | cart line, menu editor |
| `cart` | `shopping_cart` | menu, round cart button |
| `food` | `rice_bowl` | menu tab |
| `drink` | `local_drink` | menu tab |
| `snack` | `bakery_dining` | menu tab |
| `nibble` | `cookie` | menu tab |
| `noPicture` | `restaurant` | menu tile without a photo |
| `order` | `receipt_long` | menu, my orders banner |
| `cash` | `payments` | payment method |
| `qrCode` | `qr_code_2` | payment method; QR placeholder |
| `bank` | `account_balance` | payment method (old transfer) |
| `selected` | `check_circle` | chosen payment card |
| `success` | `check_circle_outline` | both payment pages |
| `check` | `check` | "copied"; chosen language |
| `copy` | `copy` | copy transfer content |
| `download` | `download` | save QR; export orders |
| `language` | `language` | language picker; first-visit question |
| `editMenu` | `restaurant_menu` | orders page, app bar |
| `logout` | `logout` | orders page, app bar |
| `ordersActive` | `notifications_active` | orders page, some active orders |
| `ordersNone` | `notifications_none` | orders page, no active orders |
| `changeMethod` | `swap_horiz` | unpaid order card |

## Tests

- New `test/shared/app_icons_test.dart`: reads the `.dart` files under `lib/` and fails, naming the file and line, if `Icons.` or `CupertinoIcons.` is used outside `app_icons.dart`. `AppIcons.` must not count as a match.
- Existing tests change only in the icon names they look for.

## Non-goals

No new look, font, dependency or `pubspec.yaml` change. Icons Flutter draws by itself (back, close and dropdown arrows) are left to `icons-new-font`.

## Acceptance criteria

| Criterion | Verified by |
|---|---|
| No direct `Icons.*` in `lib/` outside the shared file | the new test |
| Each name points at the same icon as before; no size, colour, tooltip or semantics changed | independent review of the diff |
| All gates pass, `make boundaries` included | `make check`, exit code 0 in the review report |
