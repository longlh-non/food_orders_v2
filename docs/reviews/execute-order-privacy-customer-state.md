---
task: order-privacy-customer-state
status: passed
p0: 0
p1: 0
---

# Review: order-privacy-customer-state (code-reviewer)

## Changed paths

- `lib/customer/state/my_orders.dart`: rewritten. It is still the `MyOrders.instance` singleton, now built on `OrderApiClient`.
- New: `lib/customer/state/order_key_storage.dart` (conditional export), `_logic.dart`, `_stub.dart` and `_web.dart`: the `localStorage` store `food_orders_customer_orders`.
- `lib/customer/api/payment_client.dart`: `fetchQr(orderId, {required key})` sends `X-Order-Key`.
- `lib/customer/pages/payment_qr_page.dart`: a temporary `keyFor(id) ?? ''`, until `order-privacy-customer-pages`.
- `lib/shared/api/order_api_client.dart` (fix round 1 only): `fetchMyOrdersWithIds` returns `MyOrdersReply(orders, rawIds, complete)`. `fetchMyOrders` is unchanged for its other callers.
- Tests:
  - new: `test/customer/my_orders_test.dart` and `test/customer/order_key_storage_test.dart`;
  - changed: `test/payment_client_test.dart` (the `key:` argument, plus two new tests).

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`; each ends with `exit=`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test` (+1116), `make format-check`, `make boundaries`, `make check` (first candidate) | 0 | `cstate-*.log` |
| the same five (after fix round 1) | 0 | `cstate-r1-*.log` (`cstate-r1-check.log` is the final) |

## Findings

**Round 1:** P0 0, P1 0, P2 5. All five were fixed in the fix round.
- The poll delay didn't reset to 15 s.
- A 404 on a stream tried inside a poll opened another stream in the same poll.
- An older reply could overwrite a newer merge.
- The mid-fetch test did not hold the fetch.
- `placeOrder` didn't check `_disposed`.

**Re-review 1:** P0 0, P1 0, P2 3, all deferred. The reviewer judged that the new tests would fail on the old code, including the key-loss test and the two-tab test.
- **P2-A:** a pair adopted from another tab has no order data until the next event, poll or refresh, so `ids`/`contains` and `orders` disagree for a while. **Deferred** to `order-privacy-customer-pages`: after `_persist` adopts pairs, call `unawaited(refresh())`.
- **P2-B:** `_mergedAt` is never pruned when a pair is dropped. It is small and bounded. **Deferred.**
- **P2-C:** the test "placeOrder after dispose" never reaches the code after the POST. **Deferred:** hold the POST with a `Completer`, dispose, then release it.
- Not a finding, but worth adding: a direct unit test of `fetchMyOrdersWithIds` (`rawIds` and `complete`) with a malformed entry and a non-string id.

## Decisions made during the work

- **The key-loss rule.** A pair is dropped as absent only when the reply was complete *and* its id is missing from the raw list. Reason: a stale tab or a new status makes `fetchMyOrders` skip an order it can't parse, and that must not delete its key. (Security finding; fixed in fix round 1.)
- **Two tabs.** Every write re-reads storage and merges. Reason: another tab may have added a key. The tab removes only ids it pruned itself.
- **A stream 400 is treated like a 503.** Reason: owner-approved rule in `CLAUDE.md` (2026-12-05).
- **Polling.** 15 s first, then 30 s from the second poll on. The card said "15 s at first, backing off to 30 s" without the sequence; the executor chose this one.
- **The 24 h rule uses `placedAt`**, or the end of the renew window for an expired transfer order, because an `Order` has no end time. An order placed long ago and finished recently is dropped early. Harmless: the banner shows only orders that have not ended.
- **`track(id)` stays as an in-memory legacy set** with no key and no stream, so `cart_page.dart` and `menu_page.dart` keep compiling. `order-privacy-customer-pages` removes it.
- **`main.dart` does not call `MyOrders.start()` yet.** The app does nothing new until the pages card switches over.

## Unverified

- A reload on a real phone keeps "Đơn của bạn" (after the pages card).
- The `localStorage` merge between two real browser tabs. `order_key_storage_web.dart` has no browser test.
