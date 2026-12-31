---
task: restaurant-confirm-payment-popup
status: passed
p0: 0
p1: 0
---

# Review: unpaid cards with "Đã nhận thanh toán", "Hủy đơn này" and a method switch

Reviewer: `code-reviewer` (independent, read-only), two rounds. No security
review: the card doesn't ask for one, and the change is restaurant UI, strings
and docs, with no endpoint, parsing, dependency or permission change.

## Gates

| Candidate | Command | Exit code |
|---|---|---|
| First (reviewed in round 1) | `make -j6 --output-sync=target check` | 0 (1368 app, 1240 backend tests) |
| After the P2 fixes (reviewed in round 2) | `make -j6 --output-sync=target check` | 0 (1376 app, 1240 backend tests) |

After round 2 only this report was written and the card moved.

## Round 1: P0 0, P1 0, P2 10

| # | Finding | Result |
|---|---|---|
| P2-1 | The refund note also showed when cancelling a `finished` transfer order; the card says `paid`, or a transfer in `preparing` | Fixed (code and `CLAUDE.md`) |
| P2-2 | No picker test for the two transfer methods any more | Fixed |
| P2-3 | The badge was no longer checked on an unpaid cash card | Fixed, for all three methods |
| P2-4 | The size test covered cash only | Fixed, all three methods |
| P2-5 | The size test takes the card's inner width from its divider | Deferred, harmless |
| P2-6 | The 409 text differs between buttons | Kept, see the decisions |
| P2-7 | A cash order with a total of 0 can't become a transfer (409) and the app says "Đơn này đã được xử lý", which is not the reason | Deferred, follow-up |
| P2-8 | `_pickStatus` works out the expired state a second time | Kept: it needs it before the second dialog |
| P2-9 | Older sections of the l10n README named retired strings as in use | Fixed |
| P2-10 | `CLAUDE.md` "Wording status" still names the check-payment sentence | Left: the card forbids editing that section |

## Re-review 1: P0 0, P1 0, one new P2

The fixes were confirmed. New finding N1 said that the README's "the three that
are unused" should be one. Rejected after checking: that paragraph lists 11
keys and three are unused (`orderCheckPaidNote`, `orderCancelConfirm`,
`orderChangeStatusFinishedNote`).

## Decisions made during the work

- **Button order in the yes/no dialogs:** the action first, the way out last,
  as the card orders the payment popup. The dialogs this replaces had the
  action last.
- **No dialog titles:** the question is the dialog's text, so it can wrap and
  scroll.
- **409 text:** a status change says the order was cancelled when the re-read
  shows that; otherwise the popup says "Đơn này đã được xử lý" and the other
  status buttons keep "Không thể đổi trạng thái đơn này.". The method switch
  always says "Đơn này đã được xử lý".
- **503:** a new outcome `notSetUp` of `runStaffAction`. Only the switch from
  cash to transfer has its own text for it.
- **An order that changes while the picker list is open** gets no second
  question: nothing is sent and the "already handled" message shows.
- **Button height:** the density is fixed, because Flutter makes buttons 8 dp
  lower in a browser on a computer.
- **Card defaults used:** J (the popup's last button is "Hủy"), K (refund note
  for any `paid` order, cash too), I (drafted wording).

## Follow-ups

- Remove five unused strings from the 10 ARB files:
  `orderConfirmTransferReceived`, `orderConfirmCashReceived`,
  `orderCancelConfirm`, `orderCheckPaidNote`, `orderChangeStatusFinishedNote`.
- `docs/runbook-local.md` (around lines 225, 233, 401, 516 and 606) and
  `docs/deploy.md` (around line 464) still tell the owner to tap "Đã nhận
  chuyển khoản" and describe the old questions. Outside this card's scopes.
- P2-5 and P2-7 above.

## Unverified (owner acceptance)

- Wording, button size and tap feel on a real tablet and phone.
- The method switch against a real backend, with and without the QR picture.
- The 9 non-Vietnamese languages (machine drafts), and `vi` drafts awaiting
  acceptance.
