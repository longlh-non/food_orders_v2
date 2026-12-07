# Decision log

One line per decision: **what** was decided, **why**, **who** decided, and **where** the details are. Newest at the bottom. Add a line whenever the owner decides something, or whenever an agent makes a choice that the card or `CLAUDE.md` did not settle.

- **Who:** `owner` = the owner decided or approved it. `agent` = an agent chose it while working, with the owner's rule or card as the frame; the owner can overrule it. `review` = a reviewer's finding led to it.
- **Where:** the card in `docs/tasks/` (or `docs/tasks/done/`), the review report in `docs/reviews/`, or the commit.
- `CLAUDE.md` stays the authority for the rules themselves. This file records why they are the way they are.

This log starts on 2026-12-06 and was filled in from the public-site work of 2026-12-04 to 2026-12-06. Earlier decisions (LANG, PAY, HOST, DOCKER and the like) are in `CLAUDE.md`, `docs/ci-cd-decisions.md` and `docs/staff-session-header-decision.md`.

## Public customer site (planned 2026-12-04)

| Date | Decision | Why | Who | Where |
|---|---|---|---|---|
| 2026-12-04 | Make the customer site safe first; the website password comes off the customer site **last**, and the restaurant site keeps it (PS-18). | Opening the site would expose every order with customer names, free orders and unpaid-to-cash switches, so protections have to exist before the password goes. | owner | `done/public-site-contract.md` |
| 2026-12-04 | Accept the planner's defaults for PS-1 to PS-22: prices and names come from the menu; a wrong client price is replaced silently (not refused); the key travels in headers, never the URL; session-only order feed; limiter in the backend, not in Caddy. | No new dependency; keys must stay out of the logged URLs; a Caddy rate-limit module would need a custom image. | owner | `done/public-site-contract.md` |
| 2026-12-04 | Extend the `crypto` approval to hashing the customer order key with SHA-256 (PS-5). | The database should never hold a usable key; `crypto` was already a direct dependency. | owner | `CLAUDE.md` "Dependencies" |
| 2026-12-04 | Merge `docs/release-deploy-docs` into `main` before editing `CLAUDE.md` for the contract (PS-21). | The branch had already rewritten parts of `CLAUDE.md`; editing `main` first would conflict. | owner | merge `52402a7` |
| 2026-12-04 | Tighten two accepted defaults after review: IPv6 counted per /56 and a shop-wide ceiling of 60 orders per 10 minutes (PS-14, PS-23); live-update caps of 3 per order, 32 per address, 200 in total (PS-16). Owner confirmed all five numbers. | One attacker could fill the 10,000-order store; one device could take every live-update slot; a per-address cap of 4 would cut off customers on the shop wifi. | review, then owner | `done/public-site-contract.md` (rounds 1 and 2) |
| 2026-12-04 | Waive the failing `make check` for the contract card only, then fix it properly. | The failure was 37 old `material.dart` notices, unrelated to a docs-only change. | owner | `done/public-site-contract.md` |

## Building it (2026-12-05 to 2026-12-06)

| Date | Decision | Why | Who | Where |
|---|---|---|---|---|
| 2026-12-05 | A slow order body (over 10 s) answers **400**, not 408. | 408 is not in the `CLAUDE.md` contract and changing the contract needed owner approval; 400 is already allowed for an invalid body. | review | `done/order-abuse-limits-backend.md` |
| 2026-12-05 | A customer live stream refused with **400** is handled like a 503: stop retrying and poll `GET /my-orders`. | A bad header would otherwise cause a retry every 2 s forever. | owner (approved the one `CLAUDE.md` edit) | `done/order-privacy-shared-client.md` |
| 2026-12-05 | Cancelling a stream aborts its request. | Otherwise the server keeps the stream slot until the connection dies. | review | `done/order-privacy-shared-client.md` |
| 2026-12-05 | Move the finished cards that only waited for `make check` to `done/` once `make check` was fixed. | The archive rule needs a green `make check`. | agent, from the rule | commit `7dfe98a` |
| 2026-12-05 | Silence the 37 `material.dart` notices with line-level ignores, not `material_ui`. Moving to `material_ui` is a new card that needs the owner's approval for the package. | `material_ui` is a pub package, not part of the Flutter SDK, and may not work on CI's pinned Flutter 3.47.7; the ignores hide nothing else. CI's own Flutter showed the same 37 notices, so CI was red too. | agent | `done/gates-green-material-deprecation.md`, `material-ui-migration.md` |
| 2026-12-05 | Fix the staff-login test that failed only on CI's Flutter (restore `debugPrint` inside the test body). | The check runs before tear-downs on 3.47.7. | agent | `done/gates-green-material-deprecation.md` |
| 2026-12-05 | Docker: fixed subnet `172.30.0.0/24`, Caddy at `172.30.0.10`, and `TRUSTED_PROXIES` set to exactly that address. | The backend must believe `X-Forwarded-For` only from Caddy's own address; a range or a port in the value would make it fall back to loopback. | agent, frame from PS-12 | `done/order-abuse-limits-deploy-config.md` |
| 2026-12-05 | Run cards that touch different files at the same time (e.g. a Docker-only card next to a Flutter card). | They cannot clash and it saves time; a card is held back when it shares a file or a test helper with a running one. | agent | this session |
| 2026-12-05 | One commit per card, each with its code, tests, archived card and reviews; the owner's `sample/` files are never committed. | Each commit then passes on its own and can be reverted alone. | agent, owner asked for commits | `git log` |
| 2026-12-05 | Design doc: `docs/design/`, plain-text diagrams, English with the Vietnamese UI wording quoted, a date and commit stamp. | Diagrams read the same in a terminal, on GitHub and in a PDF; the repo already uses plain text. | owner (defaults) | `done/design-doc-system-overview.md` |
| 2026-12-05 | Keep the old home path in git history; do not rewrite history. | A login name is not a credential, and rewriting history is only worth it if the repo becomes public (MDNS3). | agent, owner can overrule | `done/dev-mdns-unit-root-safe.md` |
| 2026-12-06 | mDNS: run a root-owned copy of the script from `/usr/local/lib/food-orders/` as a dynamic user with sandbox options; fall back to root with the same sandbox if Avahi refuses. | The old unit ran, as root, a script the owner could edit, from a home folder with the owner's login name in it. | owner approved `dev/**`; design by agent | `done/dev-mdns-unit-root-safe.md` |
| 2026-12-06 | Text size and weight: +2 px on body, title and label styles; body w500, titles, buttons and labels w600; both apps; no exceptions (TXT1 to TXT6 defaults). | The owner asked for bigger, bolder text; no bundled font, so w600 is safer than w500. | owner (defaults) | `text-bigger-bolder-theme.md` |
| 2026-12-06 | Keep the +2 px text size and fix the pages that overflow (menu tile, export dialog, cart, order-card actions, static order card) in the same task, instead of shrinking the step or leaving tests red. | The overflow tests guard real phones at large text sizes, and the cart and menu files are not being edited by another card right now. | owner | `text-bigger-bolder-theme.md` |
| 2026-12-06 | Payment picker: remove the old "Đặt hàng" text (PAYUI15). Show no permanent "estimated price" note, but explain any difference between the price shown and the final price (PAYUI14). | The server's menu price is final; the customer must know why it differs. | owner | `checkout-confirm-page.md`, `public-site-customer-cart-errors.md` |
| 2026-12-06 | `CLAUDE.md` may be edited by `public-site-docs` for the items that card lists (approval is per card). | Safety policy: `CLAUDE.md` edits need explicit approval per task. | owner | `public-site-docs.md` |
| 2026-12-06 | Keep a decision log here, and make a "Decisions made during the work" section a required part of every `execute-<slug>.md` review (rule added to `CLAUDE.md` "Task lifecycle"). The owner approved the `CLAUDE.md` edit for this change only; the `/execute-tasks` skill was not part of the approval, so the skill's own steps do not mention the section yet. | The reasons were spread over cards, reviews and commits, and some only lived in chat. | owner | this file, `CLAUDE.md` |
| 2026-12-07 | Run the checkout cards (strings, payment picker, confirmation screen) with the card defaults for PAYUI1 to PAYUI13: "Chuyển khoản VietQR" is today's no-amount QR transfer; nothing preselected; side-by-side cards; a separate confirmation screen; the customer's name shown on it. | The owner chose to run the cards after being told they use the defaults; the QR and picker decisions the owner has not answered individually stay open for review. | owner | `checkout-l10n-strings.md`, `checkout-payment-method-picker.md` |
| 2026-12-07 | Run the QR cards with the card defaults for QRV1 to QRV5: the customer taps the QR to enlarge it, and "save" opens the phone's share menu (Web Share with files) with today's download as the fallback. A web page can't write into Photos or the Gallery directly, and no native-plugin dependency is added. | The owner asked to run the QR cards; saving into Photos is not possible from a web page without a native app. | owner (defaults) | `qr-image-share-logic.md`, `qr-static-viewer-page.md` |
| 2026-12-07 | `CLAUDE.md` may be edited by `qr-viewer-docs` for the items that card lists (the no-amount transfer bullets and one Known-limitations bullet). | Safety policy: `CLAUDE.md` edits need explicit approval per task. | owner | `qr-viewer-docs.md` |

## Not decided yet

- Whether the `/execute-tasks` skill (`.claude/skills/execute-tasks`) should also list the "Decisions made during the work" section in its report steps (needs owner approval for that file). `CLAUDE.md` already requires it.
- The QR viewer (QRV1 to QRV5) and the payment picker (PAYUI1 to PAYUI13).
- Whether to push the branch, and whether to clean the owner's login name out of git history.
