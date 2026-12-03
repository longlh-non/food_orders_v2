---
task: qr-static-shared-model-client
status: passed
p0: 0
p1: 0
---

# Security review: qr-static-shared-model-client

This is an independent `security-reviewer` review of the candidate recorded in `docs/reviews/execute-qr-static-shared-model-client.md`.

Gates:
- `make format-check`: 0
- `make boundaries`: 0
- `make test`: 0 (952 tests)
- `make analyze`: exit 2, from the local-SDK `material.dart` deprecation baseline only. Not passed locally; CI decides.

## Result: P0 0, P1 0, P2 0

### `staticQrImage` cannot reach a URL or a file name unchecked
- It is kept only when it is a `String` that matches `menuImageName` (`^[a-z0-9][a-z0-9-]{0,63}\.(jpg|jpeg|png|webp)$`: ASCII only, no multiline flag).
- That rules out:
  - path traversal (`/`, `..`);
  - absolute and scheme URLs (`:`, `//`);
  - percent-encoding;
  - query strings and fragments;
  - whitespace and newlines;
  - capital letters and Unicode lookalikes.
- A bad value becomes null, so it only hides the static QR.
- Two more independent checks follow: `imageUrlForName` checks the name again, and the download only accepts the exact `/api/images/<name>` shape (`isSameOriginImagePath`).

### Bad orders stay isolated
The list parser and the stream parser still skip one bad order without losing the others. The method is still matched strictly by name, and an unknown status is skipped.

### Static and `paid` orders becoming visible exposes nothing new
- **Restaurant:** it now shows static orders. Their payment buttons call staff-gated routes the server already accepts, and a static order never shows as expired.
- **Customer:** only `bank_transfer` orders can be tapped.
- `GET /orders` and the stream were already open (an accepted risk).

## Notes for later cards (not findings)

- The static restaurant card still shows a `DH…` reference. A `paid` order has no main button and no badge count. Both belong to `qr-static-restaurant-orders`.
- If staff move a static order to `preparing` without confirming payment, `payment_qr_page.dart` would say "payment received". Customers can't reach that page for a static order, so this is wording only.
