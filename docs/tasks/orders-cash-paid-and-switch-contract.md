---
executor: task-executor
scopes: [docs]
workKinds: [documentation, planning]
blockedBy: [orders-split-backend-payment-time]
securityReview: required
---

# Contract: a cash order may be `paid`; new staff route cash -> static transfer

Planned 2026-12-30. **Contract first, no code.** Docs only; the backend and `OrderApiClient` follow in `orders-cash-paid-and-switch-backend`, the screens in `restaurant-confirm-payment-popup`.

Why it runs after `orders-split-backend-payment-time`: that card implements the already-archived `orders-split-contract` and still tests "cash to `paid`: 409". If `CLAUDE.md` changed first, its executor would read a rule that contradicts its own tests. Run order: payment-time backend, then this card, then the new backend card.

## Owner answers (2026-12-30)

1. **Cash may be `paid`.** A cash order may now be PATCHed to `paid`. In the UI it is reachable only through the picker ("Đổi trạng thái") on left-column cards; the waiting card's "Đã nhận thanh toán" popup for a cash order still offers only "Chuyển sang Đang chuẩn bị" and "Hủy". **This reverses the owner's 2026-11-26 "No"** (recorded in `CLAUDE.md` and `docs/decisions.md`): say "supersedes" in the new decision line.
2. **A new staff-only switch, cash -> static transfer** (today only transfer -> cash exists). The restaurant card asks "Bạn có muốn đổi phương thức thanh toán từ {current} sang {other} không?" (Có / Không) before calling either direction.
3. **The cancel question** "Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách hàng." (Có / Không) is used everywhere a cancel is asked (UI only; no contract text, but record it in `docs/decisions.md`).

## Rules to write into `CLAUDE.md` (each stated once, others cross-refer)

### A. Cash -> `paid` (PATCH)

- `PATCH /orders/{id}`: **remove** the 409 "That status doesn't fit this payment method" (the API-table sentence and the "Method and status must fit" rule). Nothing else uses that text; the backend constant goes in the backend card. Cash may be PATCHed to `paid` from any status except `cancelled`, exactly like the two transfer kinds. The "`paid` is a legal PATCH target for both transfer kinds" bullet becomes "for every payment method".
- **Cancelled still wins.** The cancelled-final rule is checked first: a cancelled cash order PATCHed to `paid` is 409 "A cancelled order can't be changed". Delete the "Which 409 wins" sentence (there is no second 409 to compete with); keep the cancelled rules as they are.
- `paymentFinishedAt`: **no new rule**, but say the consequences once: a cash order moved `awaiting_payment` -> `paid` (API only; the app doesn't offer it) gets the time at that first leave; a cash order moved `preparing` -> `paid` (the picker) or `finished` -> `paid` **keeps** its first time; a `paid` -> `preparing` or `finished` keeps it; a back-move to `awaiting_payment` clears it (unchanged).
- The 2026-11-26 cash text in "Order rules" ("for cash, `paid` is `preparing` or `finished`") and the "Cash" bullets in "Payment by bank transfer" and "Notifications" are updated: cash `paid` exists, is shown like `preparing` with a paid chip, its main button goes to `finished`, the restaurant badge counts it, the customer banner shows the plain `paid` label for it, no payment page opens (cash). The chime does not ring for it (unchanged).
- **Reports unchanged:** both Excel reports and the CSV: `finished` only for the reports, raw status in the CSV (`paid` appears for a cash order too). Add "also for cash" to the sentence "`paid` income appears once the order is finished".
- Status log: nothing new (a PATCH that changes the status is `via: patch`).

### B. New route `POST /orders/{id}/staff-switch-to-static-transfer`

Add an API-table row, next to `staff-switch-to-cash`:

- **Staff only** (`X-Staff-Session` **or** `X-Staff-Id` + `X-Staff-Password`; checked **before** the lookup, 429 only for the password headers, exactly like `staff-switch-to-cash`). No body. Nothing from the request is echoed.
- **State:** a **cash** order that is `awaiting_payment`, nothing else. It sets `paymentMethod: bank_transfer_static`; the status stays `awaiting_payment`; `paymentDueAt` stays `null` (a static order has no deadline); `paymentFinishedAt` stays `null`. Items, amount, id and customer key are untouched. The write is **one guarded statement** (`UPDATE ... WHERE id = ? AND status = 'awaiting_payment' AND payment_method = 'cash' AND payment_due_at IS NULL`), 409 when no row matched, so the first of two racing requests wins.
- **Responses:** 200 the order · 401 / 403 / 429 as the staff gate · 404 unknown id · 409 any other state (a transfer order of either kind, a cash order that is `preparing`, `paid`, `finished` or `cancelled`, an expired order) with the shared fixed text of the payment routes ("The order is not in a state that allows this") · 503 "Static QR transfer is not set up" (the existing fixed message; the static QR image is missing or invalid). Check order: staff gate, lookup (404), state (409), "not set up" (503), the guarded write. **The unpaid static cap does not refuse this route** (rule C).
- **Publishes** the updated order on the staff stream and on every customer stream that lists that order's key (like the other payment routes). The event never carries `customerKey`.
- **Status log:** one row in the same transaction as the write: `via: staff-switch-to-static-transfer`, `from_status` and `to_status` both `awaiting_payment`, the staff actor (session id and device label, or `staff-password`). The log's description changes from "every real status change" to "every real status change **and every staff method switch**" (the existing `switch-to-cash` routes, which now often keep the status, already write a row; say so). A failed log insert fails the whole change with the existing fixed 500. Check in the backend card that the `via` column has no `CHECK` list.
- **`GET /orders/{id}/payment-qr`, `confirm-payment`, `staff-switch-to-cash`, `switch-to-cash`** then treat the order as a static transfer order with no change to their rows. Because an order stored with a customer key now becomes switchable by its holder, extend the accepted-risk bullet (like the "staff back-move" one): a staff switch cash -> static lets the key holder call `switch-to-cash` on it again; it needs a prior staff action.
- An order stored **without** a customer key (before schema step 13) can still be switched by staff, but its customer can't open the static page (PS-7).
- No schema change, no new setting, no new dependency, no new rate limiter.

### C. Unpaid static cap and the switch (owner asked for a recommendation; defaults, owner to confirm, see OD1)

The cap (30 in the database, 5 per client address in memory) exists to stop **anonymous** `POST /orders` floods. A staff switch is not anonymous. Rule:

- The order **counts** toward the database total as soon as it is a `bank_transfer_static` order in `awaiting_payment` (the database count is by method and status, so no extra code), so a later customer POST is refused earlier by it.
- The switch itself is **never refused by the database total or by the per-address cap** (staff are trusted; a 503 on a staff button would be confusing, and cash orders that need switching can't be turned away). The total may therefore sit above 30 until orders move on.
- It adds nothing to the **per-address in-memory** counter (the order was placed as cash, so that counter never counted it; the counter keeps meaning "static orders this address placed itself"). A later customer or staff switch back to cash frees the database place as before.
- Write this once under "Size limits" (unpaid static cap) and in the route row.

### D. Other `CLAUDE.md` places to adjust

Search for each and fix: the PATCH API row, the "Method and status must fit" bullet, "Payment by bank transfer" (Cash bullet; the static "Staff" bullet, whose button list is replaced by the popup card later: only mention the route there), "Notifications" (cash `paid`), "Known limitations" ("Staff can set any status", "Static orders never expire", "A staff back-move makes a static order customer-switchable again"), "Order status log" ("What's recorded"), "Customer order key" if it lists the payment routes. Do **not** describe the new buttons or popups (that is `restaurant-confirm-payment-popup`'s docs part).

## `docs/decisions.md`

One line each (what, why, who, where), numbered after D13: **D14** cash may be `paid` through PATCH (supersedes the 2026-11-26 "No"; the app offers it only in the left column's picker); **D15** the new `staff-switch-to-static-transfer` route and its rules (state, 503, status stays `awaiting_payment`); **D16** unpaid static cap: counted, never refused for the staff switch; **D17** one cancel question everywhere.

## Requirements

1. Edit `CLAUDE.md` as above. **This needs the owner's explicit approval for this task** (`CLAUDE.md` is protected).
2. Add the four `docs/decisions.md` lines.
3. No code, config or other file changes.

## Non-goals

Any code, the restaurant or customer UI, an upload or "customer switches cash to transfer" route, changing `confirm-payment`, changing how the old `bank_transfer` is switched (it only goes to cash).

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| The PATCH row and rules no longer mention the "doesn't fit" 409; cancelled-final is the only 409 that can hit a cash `paid` move | `code-reviewer`, `security-reviewer` read the diff (review) |
| The new route row states gate order, state, 409/503 texts, guarded write, streams, log `via`, and the cap rule once | review |
| Every place that says "a cash order can't be `paid`" is fixed | `grep` in the review |
| D14 to D17 in `docs/decisions.md` | review |
| No code, config or other file changed | `git diff --stat` (review) |

## Open owner decisions (defaults used if unanswered)

- **OD1. Decided 2026-12-30 ("No cap"):** the staff switch is never refused by the database total or by the per-address cap, and adds nothing to the per-address counter. The switched order still counts in the database total of 30 (it is a `bank_transfer_static` order in `awaiting_payment`), so it can make the next customer static order get 503 until staff move some on.
- **OD2. Decided 2026-12-30:** yes, write the log row (`from` = `to` = `awaiting_payment`).
- **OD3. Decided 2026-12-30:** the route is `staff-switch-to-static-transfer`.
