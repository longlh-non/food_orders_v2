---
executor: task-executor
scopes: [customer, shared, docs]
workKinds: [flutter, quality-gate, documentation]
blockedBy: []
---

# Make "Sao chép nội dung" work on plain `http://`

## Why

On the no-amount transfer page (`lib/customer/pages/static_qr_payment_page.dart`), the "Sao chép nội dung" button calls `Clipboard.setData`. On Flutter web that goes **only** through the browser's async Clipboard API, `navigator.clipboard.writeText`; there is no fallback. Source: the local Flutter 3.50.1 engine, `flutter_web_sdk/lib/_engine/engine/clipboard.dart`, where `ClipboardStrategy` throws `StateError('Clipboard is not available in the context.')` when `navigator.clipboard` is null.

Browsers expose `navigator.clipboard` only in a **secure context**: `https://`, `http://localhost` or `http://127.0.0.1`. The local setup serves `http://customer.local` (laptop and phones over mDNS), which is not a secure context. So every copy fails there and the page shows "Không thực hiện được. Vui lòng thử lại." The owner hit this while testing locally (2026-12-04).

That message is wrong twice:
- retrying never helps;
- the page's hint ("select the line") does not help either, because `SelectableText`'s own "Copy" also uses `Clipboard.setData`.

On the HTTPS deployment (Caddy, `docs/deploy.md`) the Clipboard API is expected to work. That is unverified.

## Goal

1. Copying the transfer content works on plain `http://` too, through the older copy method: a hidden `<textarea>`, `select()`, `document.execCommand('copy')`.
2. When both ways fail, the message tells the customer what to do instead of "try again".

## Non-goals

- No local HTTPS and no change to `dev/**` (Caddy or nginx).
- No change to `payment_qr_page.dart`. The suspended old flow has no copy button; leave it.
- No change to the text that is copied (`staticTransferNote`), to the layout, or to `SelectableText`'s own context-menu copy (Flutter's, out of reach).
- No new dependency. `package:web` (1.1.2, already a dependency; `Document.execCommand` and `Window.isSecureContext` exist and are not deprecated there) is enough.
- No backend or API change.

## Requirements

### A web-only copy helper with a conditional export

Use the same shape as `lib/customer/download/image_download*.dart`:

- `lib/customer/clipboard/copy_text.dart`:
  `export 'copy_text_stub.dart' if (dart.library.js_interop) 'copy_text_web.dart';`
  plus a library doc comment.
- `copy_text_logic.dart` (pure, VM-testable): `Future<bool> copyWithFallback(String text, {required Future<bool> Function(String) clipboardApi, required bool Function(String) legacyCopy})`.
  - Try `clipboardApi` first. If it returns false or throws, call `legacyCopy`.
  - Return true if either one worked.
  - Never throw.
- `copy_text_web.dart`: `Future<bool> copyText(String text)` wired to the browser:
  - **`clipboardApi`:** `Clipboard.setData` from `package:flutter/services.dart`. It returns false on any exception. It does not call `navigator.clipboard` directly, so tests and the engine's behaviour stay the same on HTTPS.
  - **`legacyCopy` steps:**
    - create a `<textarea>` with `readonly`, `value = text`, `position: fixed`, off-screen, `opacity: 0`, and `font-size: 16px` (stops iOS from zooming);
    - remember `document.activeElement`, append the textarea to `document.body` and call `select()` plus `setSelectionRange(0, text.length)` (needed on iOS Safari);
    - call `document.execCommand('copy')` and keep its result;
    - in a `finally`: remove the textarea and give focus back to the element that had it, if it is still in the page;
    - return the `execCommand` result, or false on any exception.
- `copy_text_stub.dart`: `copyText` returns the `Clipboard.setData` result (true, or false on an exception) with no fallback, so widget tests on the VM still see the mocked `Clipboard.setData` platform call.

**User activation:** `execCommand('copy')` only works during a user gesture. The tap must reach `legacyCopy` without waiting on a timer or a network request. The awaited `Clipboard.setData` failure comes back as a microtask or a platform-message reply, so the transient activation (about 5 s in Chromium, 1 s in Safari) should still be there. That is **unverified**: record it as owner acceptance, and do not try to prove it with an agent.

### The page

- `StaticQrPaymentPage` gets an optional `Future<bool> Function(String)? copyText` parameter for tests (like `saveImage`). It defaults to the helper's `copyText`.
- `_copy` uses it:
  - true: "Đã sao chép", as today;
  - false: the new failure text (below) instead of `customerPayActionFailed`.
- `customerPayActionFailed` stays for the switch-to-cash failure.

### New string

- New key `paymentStaticCopyFailed` in **all 10** ARB files, with `@` metadata in `app_vi.arb`. Regenerate with `flutter gen-l10n` and check the generated files in.
- vi draft: "Không sao chép được. Vui lòng tự gõ nội dung trên khi chuyển khoản." The **owner must accept** this wording; record it as pending in the "Language review log" of `docs/runbook-local.md`.
- en: "Couldn't copy. Please type the content above in your transfer."
- The other 8 languages are machine-translated and unverified, as for every other string (`CLAUDE.md` "Languages").

### Docs

- `docs/runbook-local.md` 4e: one line saying copying on `http://customer.local` uses the browser's older copy method, and that whether it works on each phone browser is the owner's check.
- `CLAUDE.md` "Payment by bank transfer", the "Sao chép nội dung" sentence: add "(on plain `http://` it falls back to the browser's older copy method; if both fail, the page asks the customer to type the content)". **This needs the owner's explicit approval at execution time** (Safety policy). Without it, skip this edit and say so in the review.

## Tests (written with the change)

- `test/customer/copy_text_logic_test.dart` (or next to the existing customer tests). For `copyWithFallback`:
  - API works: legacy is not called, result true;
  - API returns false: legacy is called, result is legacy's;
  - API throws: legacy is called;
  - both fail: false;
  - legacy throws: false, nothing escapes.
- `test/static_qr_payment_page_test.dart`:
  - The existing "copy puts exactly the items text on the clipboard" keeps passing through the stub. If the default copy path changes how the test sees `Clipboard.setData`, inject `copyText` instead.
  - Replace "a refused clipboard shows the failure text" with an injected `copyText` that returns false. The page shows the new vi text, not "Đã sao chép" and not "Không thực hiện được. Vui lòng thử lại."
  - An injected `copyText` that returns true shows "Đã sao chép" and receives exactly `staticTransferNote(order.items)`.
- `test/shared/arb_completeness_test.dart` passes with the new key.

## Acceptance criteria

| # | Criterion | How verified |
|---|---|---|
| 1 | The fallback order and its never-throw rule | the logic unit tests |
| 2 | The page shows the new text on failure and "Đã sao chép" on success, copying exactly the note | widget tests |
| 3 | No `package:web` / `dart:js_interop` import reaches the VM (tests compile) | `make test` exit 0 |
| 4 | Formatting, analysis, boundaries | `make format-check`, `make analyze`, `make boundaries` exit 0 (the existing 3.50.1 `deprecated_member_use` infos are known and unrelated; record the exit codes honestly) |
| 5 | All 10 ARB files have the key | `arb_completeness_test` |
| 6 | Copy works on `http://customer.local` in desktop Chrome, Android Chrome and iPhone Safari, and the pasted text equals the shown line | **owner acceptance, unverified by agents** |
| 7 | Copy still works on the HTTPS deployment | **owner acceptance, unverified** |

## Environment limits

- Agents can't open a phone browser, and they don't drive the local browser for this check. Rows 6 and 7 stay "unverified" until the owner tries them.
- `security-reviewer` is not required: no endpoint, parsing, network or permission change. The helper writes only the shown note to the clipboard and never reads it.
