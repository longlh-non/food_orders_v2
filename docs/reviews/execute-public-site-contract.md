---
task: public-site-contract
status: passed
p0: 0
p1: 0
---

# Review: public-site-contract (code-reviewer)

The candidate is the docs-only `CLAUDE.md` contract plus the card, with the owner's defaults recorded (2026-12-04). It sits on top of merge `52402a7` (`docs/release-deploy-docs`).

## Gates (first candidate, local Flutter 3.50.1)

| Command | Exit | Log |
|---|---|---|
| `make check` | 2 | `scratchpad/check.log`: stops at `make analyze` on 37 pre-existing `deprecated_member_use` infos in untouched `.dart` files |
| `make format-check` | 0 | `scratchpad/format-check.log` |
| `make test` | 0 | `scratchpad/test.log` (+1021) |
| `make backend-analyze` | 0 | `scratchpad/backend-analyze.log` |
| `make backend-test` | 0 | `scratchpad/backend-test.log` (+1010) |
| `make boundaries` | 0 | `scratchpad/boundaries.log` |

`scratchpad` = `/tmp/claude-1001/s/404615476122/scratchpad/`.

## Round 1 findings (P0 0, P1 1, P2 8)

- **P1-1: one client can fill the 200-slot customer stream cap.** The stream answers 200 even when no key matches, so any 43-character base64url string is accepted. The cap is only global. The reason the text gives for the cap ("a key can be had by anyone who places one order") is wrong, because no order is needed at all.
- **P2-1:** the removal trigger of the "Contract ahead of code" note leaves out the app-side tasks (`order-privacy-*`, `public-site-customer-cart-errors`).
- **P2-2:** the static flow still says the amount is "the repository's order".
- **P2-3:** three untouched lines now contradict the contract:
  - Backend intro: "streams to all connected clients";
  - Safety policy: "any device can create or mutate orders";
  - the 429 bullet: "behind the proxy every request looks the same".
- **P2-4:** the step-13 deploy bullet has no rollback warning, and doesn't say that a backend without staff credentials shows an empty kitchen screen.
- **P2-5:** the browser-storage rules leave three cases open:
  - drop a key only on a 200 reply that lacks it;
  - which entry goes at 21;
  - whether duplicate keys are a 400.
- **P2-6:** there is no weak-point text for the customer key: it sits in `localStorage` with no CSP, and a lost `POST` reply loses the key. Hand this to `public-site-docs`.
- **P2-7 (optional):** move the method/status pair check into the body-400 step.
- **P2-8:** `make check` is not green. Name the log behind each exit code.

## Re-review 1 (after fix round 1)

Gates:

| Command | Exit | Log |
|---|---|---|
| `make format-check` | 0 | `scratchpad/round1-format-check.log` |
| `make check` | 2 | `scratchpad/round1-check.log`: the same 37 analyzer infos |

**Earlier findings:** P1-1 and P2-1 to P2-5 and P2-7 are fixed in `CLAUDE.md`. P2-6 is only half done: the hand-off is not in `public-site-docs`.

**New findings: P0 0, P1 2, P2 7.**

- **N-1 (P1): the cap of 4 streams per address cuts off ordinary in-shop customers.** Every phone on the shop wifi, and on carrier NAT, shares one address. The app also has no rule for a stream 503 or 404, so it retries every 2 s. Fix:
  - cap streams per order (3) instead;
  - keep a per-address backstop of about 32;
  - write the client fallback rule.
- **N-2 (P1): the implementing cards still describe the old design.** `order-abuse-limits-backend.md` still says `/64` and least-recently-seen eviction, and has no global ceiling. `order-key-backend.md` has no stream 404 and no per-address cap.
- **N-3 (P2):** lines 72 and 79 of the card are stale.
- **N-4 (P2):** the ceiling makes a total outage cheap (3 addresses). Say so.
- **N-5 (P2):** a request refused with 429 should not count.
- **N-6 (P2):** the overflow bucket's scope, and the `/56` caveat.
- **N-7 (P2):** the step-13 text is wrong in two places. Without staff credentials, staff see the login screen saying it is disabled (not "no orders"). A rollback must include the app builds.
- **N-8 (P2):** the key weak points belong in `public-site-docs`.
- **N-9 (P2, needs the owner):** rows PS-8, PS-13, PS-14, PS-16 and PS-23 need the owner's confirmation before the card can be archived.

## Re-review 2 (after fix round 2)

| Command | Exit | Log |
|---|---|---|
| `make format-check` | 0 | `scratchpad/round2-format-check.log` |
| `make check` | 2 | `scratchpad/round2-check.log`: stops at `analyze` on the same 37 infos, so `test`, `backend-*` and `boundaries` did not run this round (docs-only diff) |

**N-1 to N-8 are fixed.** The contract was checked for feasibility against `orders_api.dart`, `server.dart`, `order_api_client.dart` and `staff_login_page.dart`. **P0 0, P1 0, P2 7.**

### Deferred follow-ups

Apply each one before the named card runs:

- **P2-A:** `order-privacy-shared-client` must explicitly abort the fetch when a stream is cancelled (`AbortableRequest`), with a test. Check the open-stream count in a real browser.
- **P2-B:** the client rule must cover a stream **400**: stop and poll, or treat it like a 404, never retry every 2 s. Add it to `CLAUDE.md` and to `order-privacy-shared-client`.
- **P2-C:** add to Known limitations: about 67 orders from about 7 addresses can hold all 200 stream slots until a restart, and cancelling those orders frees nothing. Optional fix: match only orders that have not ended. This goes to `public-site-docs` or `order-key-backend`.
- **P2-D:** add `order-key-backend` to the `blockedBy` of `order-abuse-limits-backend` and update its reason line.
- **P2-E:** `public-site-docs`: its branch-merge section is done (`52402a7`), and its risk rewrites are partly done. Reduce both to a check.
- **P2-F:** `public-site-contract` row PS-13: strike out "(oldest dropped)".
- **P2-G:** `make check` is not green, because of the 37 pre-existing `analyze` infos on the local Flutter 3.50.1. This needs an owner waiver, or a green CI run on the pinned Flutter 3.47.7.

### Archive blockers

- **N-9:** the owner must confirm PS-8, PS-13, PS-14, PS-16 and PS-23.
- **P2-G:** the waiver or CI run above.

## Archive (2026-12-04)

- **N-9:** the owner confirmed PS-8, PS-13, PS-14, PS-16 and PS-23 with the values above.
- **P2-G:** the owner waived `make check` exit 2 for this docs-only card. Cause: 37 pre-existing `deprecated_member_use` infos on the local Flutter 3.50.1; logs in `scratchpad/round2-check.log`.
- The card is archived to `docs/tasks/done/`. The other P2 follow-ups stay open, as listed above.
