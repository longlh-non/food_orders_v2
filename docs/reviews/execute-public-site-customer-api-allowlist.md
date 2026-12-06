---
task: public-site-customer-api-allowlist
status: passed
p0: 0
p1: 0
---

# Review: public-site-customer-api-allowlist (code-reviewer)

PS-17 was answered "yes" (the owner accepted the defaults on 2026-12-04).

## Changed paths

- `deploy/Caddyfile` (systemd path) and `deploy/docker/Caddyfile` (Docker path), customer host block only. The upstream differs (`localhost:3000` against `backend:3000`); everything else is the same.
- The body of the customer `handle_path /api/*` is now a `route { }` with, in this order:
  1. the cross-site 403;
  2. the 64 KB `request_body`;
  3. two matchers, `@customer_get` and `@customer_post` (method plus `path_regexp`);
  4. one `reverse_proxy` per matcher, each keeping `flush_interval -1` and `header_up -Authorization`;
  5. a final `respond 404`.
- Comments only: "EventSource" corrected to "streamed fetch (package:http, not EventSource)", and a pointer that the picture-name rule exists in three places.

The restaurant host block is unchanged. `import demo_gate` is still on both hosts. There is no `trusted_proxies`.

## Allow-list

| Route (after the `/api` strip) | Method | Called by the app |
|---|---|---|
| `/menu`, `/toppings`, `/payment-info` | GET | yes |
| `/images/<name>.<jpg\|jpeg\|png\|webp>` | GET | yes (menu pictures, QR, QR download) |
| `/my-orders`, `/my-orders/stream` | GET | yes |
| `/orders/<id>/payment-qr` | GET | yes |
| `/orders` | POST | yes |
| `/orders/<id>/switch-to-cash`, `/orders/<id>/renew-payment` | POST | yes |

Everything else answers 404 from Caddy: the staff login, `GET /orders`, `GET /orders/stream`, the export, `PATCH`, menu writes and the two staff payment routes. The executor grepped the apps and found no route that the card's list misses.

## Gates

Logs are in `/tmp/claude-1001/s/404615476122/scratchpad/`.

| Command | Exit | Log |
|---|---|---|
| `make check` | 0 | `allow-check.log` (before the comment-only rewording) |
| `make check` (final, after the comment fixes) | 0 | `allow-final-check.log` |

`make check` doesn't touch the Caddyfiles. **Caddy was not run by anyone.** `caddy validate` and `caddy adapt --pretty` are the owner's.

## Findings: P0 0, P1 0, P2 2 (both fixed)

- A re-wrapped comment left an orphan line in `deploy/Caddyfile`. **Fixed.**
- The "keep in step" comment now names `backend/lib/menu_image.dart` and `lib/customer/download/image_download_rules.dart`, which hold the same picture-name rule. **Fixed.**

## Decisions made during the work

- **`route { }` plus two `reverse_proxy @matcher` lines, not `handle` blocks and not a CEL `expression`.** Caddy sorts `handle` and `respond` ahead of `reverse_proxy`, which would break the order "403, limit, forward, 404". The `route` keeps the written order. A CEL matcher's availability in 2.6.2 is uncertain.
- **Two `path_regexp` matchers, one per method,** so method and path match together and the list stays short.
- **GET only for the read routes; no HEAD and no OPTIONS.** The card lists GET only, the app never sends the others, and allowing HEAD could reach the stream route. Whether the browser or the Flutter service worker ever sends HEAD or OPTIONS is unverified.
- **Order id is `[^/]+`.** The backend accepts any non-empty id up to 64 characters, and decides existence and state. A stricter class such as `[A-Za-z0-9_-]{1,64}` would remove the reliance on the backend. It needs a check of the id format first (the app uses time-based digits).
- **The image name is `[a-z0-9][a-z0-9-]*` plus the four extensions, with no 64-character cap at the proxy,** because the executor wasn't sure the Caddyfile lexer leaves `{0,63}` alone. The backend enforces the cap with a 400.
- **`path_regexp` for every route,** so matching is case-sensitive. Plain `path` is case-insensitive in Caddy 2. A wrongly cased path gets 404.

## Unverified (owner)

- `caddy validate` and `caddy adapt --pretty` accept both files. The adapted JSON must have the `route` inside `handle_path`, in the order 403, `request_body`, two proxies, 404.
- The curl lists in the security report, on both hosts.
- The customer app works fully in a browser: menu, order, payment pages, live updates, QR download, and an id with a `%`-escaped character end to end.
- Whether the service worker sends HEAD or OPTIONS.
