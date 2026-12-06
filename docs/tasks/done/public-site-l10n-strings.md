---
executor: task-executor
scopes: [shared]
workKinds: [flutter, quality-gate]
blockedBy: [public-site-contract]
---

# l10n: customer texts for menu changes, too many orders, busy transfer and lost orders

Planned 2026-12-04. Strings only (no widget uses them yet). Decision PS-19 in `public-site-contract`: the vi drafts below need the owner's acceptance; the other 9 languages are machine drafts, unverified (as LANG5).

## Sources

`lib/shared/l10n/app_vi.arb` (template, `@key` metadata), the other 9 `app_*.arb`, `lib/shared/l10n/README.md`, `test/shared/arb_completeness_test.dart`, CLAUDE.md "Languages", the existing customer keys (`customerOrder...`, `customerCart...`) for naming.

## Goal

Add these keys to **all 10** ARB files (names may be adjusted to the existing naming; vi drafts):

| Key | vi draft | Used by |
|---|---|---|
| `customerOrderMenuChanged` | "Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra lại giỏ hàng rồi đặt lại." | cart, 409 |
| `customerOrderTooMany` | "Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút." | cart, 429 |
| `customerTransferBusy` | "Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền mặt hoặc thử lại sau." | cart, 503 static cap |
| `customerOrderNotFoundHere` | "Không tìm thấy đơn này trên thiết bị. Vui lòng hỏi chủ quán." | payment pages, 404 from a key route |

Then run `flutter gen-l10n` (through `flutter pub get` / `make test`) and commit the regenerated `app_localizations*.dart` with the ARB change. Before adding a key, check whether an existing key already says the same thing (e.g. a payment-page "not found" text); reuse it instead and say so in the review.

## Non-goals

Using the strings (the cart and pages cards), changing existing wording, backend texts (LANG6).

## Tests written with the change

`test/shared/arb_completeness_test.dart` passes (every key in all 10 files). No new test needed.

## Acceptance criteria -> verification

| Criterion | Verified by |
|---|---|
| All 10 ARBs have the keys; generated files committed | `make test` exit 0 (gate) |
| Gates | `make analyze`, `make format-check` exit 0 |
| vi wording accepted | owner acceptance (pending until then) |
| Other 9 languages | unverified (machine drafts), recorded in the README review log as before |
