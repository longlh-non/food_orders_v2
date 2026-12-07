---
task: checkout-payment-method-picker
status: passed
p0: 0
p1: 0
---

# Review: checkout-payment-method-picker (code-reviewer)

No security review: UI only. Owner go-ahead with the card defaults for PAYUI1 to PAYUI13 on 2026-12-07 (recorded on `checkout-l10n-strings` and in `docs/decisions.md`); PAYUI14 and PAYUI15 answered 2026-12-06.

## Changed paths

- `lib/customer/pages/payment_method_picker.dart` (new): `PaymentMethodPicker` (stateless: `methods`, `selected`, `enabled`, `showOffReason`, `onSelected`) and the top-level `paymentMethodIcon` and `paymentMethodLabel`. Each option is a `Material` + `InkWell` card, minimum 48 px, icon 36 px above the label. Selected: `primaryContainer`, 2 px `primary` border, `check_circle`. Unselected: surface and 1 px `outlineVariant`. Disabled: `onSurface` at 38% and not tappable, with `customerTransferOff` inside the card when the info call said no. Semantics: container, button, selected, inMutuallyExclusiveGroup, enabled. Layout: a `LayoutBuilder`; side by side when each card gets at least `paymentCardMinWidth = 120` × the text scale, otherwise stacked. No hard-coded `fontWeight` or `fontSize`; no `FilledButton`.
- `lib/customer/pages/cart_page.dart`: the heading and the picker replace the `RadioGroup`; `_method` is `PaymentMethod?` and starts `null` (nothing preselected); `_checkTransfer` sets it back to `null`; with no usable method, nothing is sent and `customerChooseMethodFirst` shows under the picker (error colour, `liveRegion`, scrolled into view), also together with the name SnackBar; the silent cash fallback in `_placeOrder` is removed. A 503 on a transfer order still switches the cart to cash. The button still says "Đặt hàng" (the confirmation card changes it).
- Tests: `test/cart_page_test.dart`, `test/customer/cart_menu_integration_test.dart`, `test/customer_l10n_test.dart`.
- Icons: `Icons.payments` (cash), `Icons.qr_code_2` (transfer), `Icons.account_balance` (the suspended old transfer, shown only in tests), `Icons.check_circle`; all in Flutter 3.50.1 and the CI pin 3.47.7 (the build passed there).
- For `material-ui-migration`: the new file carries one more `deprecated_member_use` ignore (the card says 37; it is now 38).

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make analyze`, `make test`, `make format-check`, `make boundaries`, `make check` | 0 | `co2-*.log` |
| `make check` (final, after the prompt-style fix; app +1231, backend +1166) | 0 | `co2-final-check.log` |
| `make check` on CI's pinned Flutter 3.47.7, on a copy of the tree | 0 (+1231, backend +1166) | `co-pin-check.log` |

## Findings: P0 0, P1 0, P2 3

- **P2-1 (fixed):** the prompt used a bare `TextStyle(color: error)`, so it would not follow the theme's text size. It now uses `textTheme.bodyMedium` with the error colour.
- **P2-2 (deferred):** `Scrollable.ensureVisible` for the prompt is guarded by `target != null` and runs once, in a lazily built list; at 360 px and x2.0 the prompt itself is not covered by a visibility test. **Follow-up:** add a prompt-visibility assertion at 360 px x2.0 in `vi`.
- **P2-3 (deferred):** no layout test between x1.0 and x2.0 (the 1.3 boundary with the reason text), nothing taps a card while `_sending`, and the 503 test checks `picker.selected` rather than the visible check icon on the cash card. **Follow-up:** add those three tests. The test font draws square glyphs and ignores weight, so the layout tests prove "no exception, label rect inside card rect, no `didExceedMaxLines`", not how real Lao, Japanese or Vietnamese text looks.

Confirmed by the reviewer: every goal is met; the POST body, statuses, hand-off, failure block, 409 "what changed" list, empty-cart branch and `MenuState.load()` are untouched; cash is selected and visible after a 503 on a transfer order; the old flow is still suspended; the owner's request is delivered and nothing else; no test is weaker (the `RadioListTile` checks became `PaymentMethodPicker.methods`, `enabled` and `selected`).

## Decisions made during the work

- **`enabled` and `showOffReason` are `Set<PaymentMethod>`**, which works for two or three cards.
- **The old `bank_transfer` card uses `Icons.account_balance`** (the card named no icon; the old flow is suspended and shown only in tests).
- **The gap between cards is 8 px** (private); the 120 rule is the named public constant. With the old transfer on, three cards get about 104 px each at 360 px and stack even at x1.0 (the rule working as written; tests only).
- **`openCart` in the tests defaults to choosing cash** so existing tests keep their intent; tests that need "nothing chosen" pass `method: null`.
- **`showButton` scrolls to the end of the list** instead of `ensureVisible`, because the button is the last item and `ensureVisible` stopped short on the lazily built list.
- **`paymentCardMinWidth = 120` was not tuned:** the 360 px tests at x2.0 in `vi`, `lo` and `ja` pass.

## Unverified

- How the cards, icons and colour change look on a phone, and real Lao, Japanese and Chinese labels in the cards.
- A screen reader announcing the live-region prompt; the keyboard open while the prompt appears.
- That PAYUI4 (nothing preselected) is what the owner wants in practice: it reverses the earlier safety choice that cash is the default.
