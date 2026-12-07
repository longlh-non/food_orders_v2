---
executor: task-executor
scopes: [customer]
workKinds: [flutter, quality-gate]
blockedBy: [text-bigger-bolder-theme, public-site-customer-cart-errors]
---

# Bigger, bolder text: the widgets that set their own weight or size

## Why

`text-bigger-bolder-theme` makes the text bigger and bolder in the shared theme. A theme can't reach a widget that sets its own `fontWeight` or `fontSize`. This card goes through every such place in `lib/` and records a decision for each. With the default answers, only **one line of code** changes (the category tab label weight), plus tests.

Assumes the answers to TXT1-TXT5 recorded on `text-bigger-bolder-theme`, plus TXT5 below. Write the owner's TXT5 answer in a "Decided by the owner" section before you start.

## Sources

- The planner's search of `lib/` (excluding the generated `l10n/app_localizations*.dart`) for `fontSize`, `FontWeight`, `TextStyle(`, `textTheme.`, as of 2026-12-05. **Re-run the search before you start**: the queued public-site cards change these files, and line numbers will have moved.
- `test/menu_page_test.dart`: "the selected tile is highlighted, and it follows taps" pins the selected label to `FontWeight.bold` and the others to "not bold"; "the tab bar fits at 360 px (text x$scale)" checks that no tab label is cut.

## Inventory and proposed decision

**A. Sets a weight or a size of its own (needs a decision):**

| Place | What it does today | Proposal (default) |
|---|---|---|
| `lib/customer/pages/menu_page.dart` `_CategoryTile` (about line 392) | tab label: `labelMedium` with `selected ? FontWeight.bold : FontWeight.w500` | **Change (TXT5):** unselected follows the theme (`labelMedium`, w600 after the theme card), selected stays `bold` (w700). Today the explicit `w500` would make the unselected tabs *lighter* than the rest of the app. The selected tab is still told apart by its red colour, tinted background and no shadow. |
| `menu_page.dart` "Đơn của bạn" banner title (about line 518) | `TextStyle(color: ..., fontWeight: FontWeight.bold)`; the size comes from the theme | **Leave.** It already grows with `bodyMedium` and stays bold (heavier than the w500 body text around it). |
| `menu_page.dart` `_SoldOutLabel` (about line 751) | `labelLarge` + `bold`, white on a dark pill | **Leave.** It grows with `labelLarge` and stays bold. The 360 px sold-out test covers it. |
| `menu_page.dart` `_CategoryBar` (about line 302) | tab height = `textScaler.scale(16) + 64`: room for one label line of about 16 px | **Leave, but test it.** Planner's estimate: with `labelMedium` at 14 px the content is about 66 px at x1.0 (room 80) and about 86 px at x2.0 (room 96). Taller line heights for Lao could eat that margin; the new tests below check it. If they fail, change `16` to the label's real line height (from `labelMedium`), not a bigger guess. |
| `lib/customer/clipboard/copy_text_web.dart` (about line 46) | `fontSize = '16px'` on an invisible, off-screen text box used only for copying | **Leave.** Not visible; 16 px stops iOS Safari from zooming in. Not app text. |

**B. Only set a colour, so they already follow the theme (no change):** a `TextStyle(color: ...)` keeps the theme's size and weight, because it inherits the rest.

- error lines: `cart_page.dart` (the failure text), `payment_qr_page.dart` (two), `static_qr_payment_page.dart` (two), `export_month_dialog.dart`, `menu_edit_page.dart`, `staff_login_page.dart`, `menu_item_form_dialog.dart`, `orders_page.dart` ("Hết hạn thanh toán");
- the banner rows (`#id`, status, price) in `menu_page.dart`; the "QR failed" text in `static_qr_payment_page.dart`; the primary-coloured line in `order_status_dialogs.dart`.

**C. Pick a theme role, so the theme card already changes them (no change):** `cart_page.dart` total (`titleLarge`), `add_food_dialog.dart` (`titleSmall`), menu tile name and price (`titleSmall`), payment pages (`titleMedium`, `labelMedium`, the old page's amount `headlineSmall`, unchanged on purpose), `orders_page.dart` card title (`titleMedium`), toppings (`bodySmall`), total (`titleSmall`).

If the owner picked an exception in TXT4 (for example "prices stay at today's size"), the matching rows of C move to A and get an explicit style here. **If that touches `lib/restaurant/pages/orders_page.dart`, add `order-privacy-restaurant-feed` to `blockedBy` first** (that queued card rewrites the same file).

## Goal (default answers)

1. In `_CategoryTile`, drop the explicit `FontWeight.w500` so an unselected label takes `labelMedium`'s weight from the theme; the selected label stays `FontWeight.bold`. One line.
2. Nothing else in `lib/` changes unless the owner chose an exception (see above).
3. No `TextScaler` clamp, no new dependency, no theme change (that card is done).

## Non-goals

- Re-tuning the theme sizes (that is TXT1 on the theme card).
- Layout redesigns. If a new test below fails, the smallest fix that keeps the text whole (wrap, `Flexible`, or the real line height in the tab bar) is in scope; anything bigger: stop and report.

## Tests written with the change

In `test/menu_page_test.dart`:

- Extend "the selected tile is highlighted, and it follows taps": an unselected label's `fontWeight` equals `Theme.of(context).textTheme.labelMedium!.fontWeight`; the selected one is still `FontWeight.bold`; they differ.
- **New:** "the tab bar fits at 360 px (text x2.0) in `lo`, `ja` and `vi`": no exception, 4 tabs, no label cut (same check as the existing tab bar test), and each tile's height is within its `Tab`. `lo` and `ja` cover the taller and the denser script line heights, which the existing tab test (Vietnamese only) does not. No screen in the app is left without a 360 px / large-text test after this (the planner found one on every page and dialog; the tab bar in other scripts at x2.0 was the gap).

All existing tests stay green, in particular every 360 px / x2.0 test listed on `text-bigger-bolder-theme`.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| Unselected tab labels use the theme's `labelMedium` weight; the selected one is bold | `menu_page_test.dart` via `make test` (gate) |
| Tab bar fits at 360 px, text x2.0, in `vi`, `lo`, `ja` | new test (gate) |
| Every place in inventory table A has its decision applied; the re-run search finds no hard-coded weight or size missing from the table | `code-reviewer` (review) |
| Only `menu_page.dart` and `menu_page_test.dart` changed (plus any files of an owner-chosen TXT4 exception) | `code-reviewer` (review) |
| `make check` green | `make check` exit 0 (gate) |
| The tabs and the banner look right on the phone; the selected tab still stands out | owner acceptance on the phone: **unverified** until done |

## Environment limits

The test font ignores weight, so whether w600 versus w700 on the tabs is visibly different is for the owner's eyes only (see "Font check" on the theme card).

## Queue position

Blocked by `text-bigger-bolder-theme` (it needs the new `labelMedium` weight) and by `public-site-customer-cart-errors`, the last queued card that edits `menu_page.dart`; it already waits for `order-privacy-customer-pages`, which waits for `order-privacy-customer-state`, the other two cards on that file. Run it right after `public-site-customer-cart-errors` is archived.

## Open decision (owner)

- **TXT5: unselected category tab weight.** Default: **follow the theme (w600)**, selected stays bold (w700). Alternative: keep unselected at w500 so the selected bold tab stands out more by weight (it would then be lighter than the rest of the app's labels).

## Owner answers (2026-12-06)

The owner answered "text size (TXT) all defaults": TXT1–TXT6 take the defaults written in `text-bigger-bolder-theme` and in this card. Card 1 runs first; this card waits for it and for `public-site-customer-cart-errors`.
