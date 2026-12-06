# 1. System overview: what runs where

Describes the code as of 2026-12-05, commit f6d5c9a.

Part 1 of 4 (index and markers: [`README.md`](README.md)). Next: `02-app-architecture.md`,
`03-backend-architecture.md`, `04-tradeoffs.md`. This file draws the parts, how requests travel and
where things live on a server and on the laptop. It has no step-by-step commands: those are in
`docs/deploy.md` (server), `docs/runbook-local.md` (laptop) and the `local-ops` skill
(`.claude/skills/local-ops/SKILL.md`).

> **Read this first: today the backend and the apps don't match.** The backend half of the
> "public customer site" work has shipped; the app half and the proxy half have not. So, at this
> commit, the backend requires a staff session and a per-order customer key that the apps don't
> send yet. Details in section 7. Sections 1 to 6 describe the code as it is.

## 1. Components

| Part | Repo path | One line |
|---|---|---|
| Customer web app | `lib/customer/` (entry point `lib/customer/main.dart`) | The menu, cart and payment pages a customer opens on a phone. Its own web build. |
| Restaurant web app | `lib/restaurant/` (entry point `lib/restaurant/main.dart`) | The orders screen, staff login, menu editor and month export for staff. Its own web build. |
| Shared code | `lib/shared/` | Used by both apps: the HTTP and live-stream client (`api/order_api_client.dart`), the order cache (`api/order_repository.dart`), the models (`models/`), `formatVnd` (`money.dart`), the chime, the language controller and the 10 language files (`l10n/`), the theme. |
| Dev split view | `lib/dev/demo.dart` | Dev only: both apps side by side in one browser tab. Never built for a server. |
| Backend | `backend/` (entry point `backend/bin/server.dart`) | One Dart `shelf` process on port 3000 that serves every `/api/*` route and the live order streams. |
| Database | `orders.db` (path from `ORDERS_DB`) | SQLite: **one file**, opened by the backend process. There is no database server and no database container. |
| Images folder | `images/` (path from `IMAGES_DIR`) | Menu pictures and the payment QR picture, served read-only by `GET /images/{file}`. Public. |
| Proxy | `deploy/Caddyfile`, `deploy/docker/Caddyfile` (server); `dev/Caddyfile` or `dev/nginx.conf` (laptop) | Caddy is the only public door: it serves the two web builds as plain files and forwards `/api/*` to the backend. nginx is an optional local alternative only. |

There are two `main.dart` files on purpose: two entry points give two separate web builds
(`deploy/build.sh` writes `build/customer` and `build/restaurant`), which run in the browser as
independent programs and are served on two different host names.

```text
          customer's phone                               staff tablet
     +------------------------+                  +------------------------+
     | browser                |                  | browser                |
     |  customer web build    |                  |  restaurant web build  |
     |  lib/customer/ +       |                  |  lib/restaurant/ +     |
     |  lib/shared/           |                  |  lib/shared/           |
     +-----------+------------+                  +-----------+------------+
                 | https://customer.example.com              | https://restaurant.example.com
                 | (laptop: http://customer.local)           | (laptop: http://restaurant.local)
                 v                                           v
     +-------------------------------------------------------------------------+
     | Caddy (proxy)                                                           |
     |   /api/*  -> strip "/api", 64 KB body limit -> backend                  |
     |   else    -> web build files (server) or the dev server (laptop)        |
     +-------------------------------------+-----------------------------------+
                                           | 127.0.0.1:3000 (Docker: backend:3000)
                                           v
     +-------------------------------------------------------------------------+
     | backend: one Dart shelf process (backend/bin/server.dart)               |
     |   StaffApi -> MenuApi -> ImagesApi -> OrdersApi   (shelf Cascade)       |
     +----------------+-----------------------------------+--------------------+
                      |                                   |
                      v                                   v
            orders.db (SQLite file)              images/ (pictures, read-only)
```

Checked against: `lib/customer/main.dart`, `lib/restaurant/main.dart`, `lib/dev/demo.dart`,
`lib/shared/` (folder listing), `deploy/build.sh`, `backend/bin/server.dart` (`main`: `Cascade`
order, `openDatabase`, `imagesDirPath`, port 3000), `deploy/Caddyfile`, `dev/Caddyfile`,
`dev/nginx.conf`.

## 2. Request flow: one `POST /orders`

The browser loads the app from its own host, then calls `/api/...` **on the same host**:
`OrderApiClient` uses the relative base URL `/api`. Caddy matches `/api/*` with `handle_path`,
which strips the `/api` prefix (the backend sees `/orders`), and forwards the request to the
backend: `localhost:3000` on the systemd path and on the laptop, `backend:3000` (the Compose
service name) in Docker. Because the page and the API share one origin, the browser needs no CORS.
(The backend's menu and order routes still add CORS headers through the `shelf_cors_headers`
middleware, and the hijacked stream writes `Access-Control-Allow-Origin: *` itself; same-origin
calls don't need them.)

Deployed path, customer host (the restaurant host is the same apart from its web root):

```text
Browser               Caddy (customer.example.com)              backend :3000        SQLite
   |                        |                                       |                  |
   | GET /  (no password)   |                                       |                  |
   |----------------------->| basicauth (import demo_gate): 401     |                  |
   |<-----------------------|                                       |                  |
   | GET /  + Authorization |  (browser asks for the shared         |                  |
   |----------------------->|   website password once)              |                  |
   |                        | basicauth ok -> file_server           |                  |
   |<-- index.html, main.dart.js (plain files from the web root)    |                  |
   |                        |                                       |                  |
   | POST /api/orders       |                                       |                  |
   | + Authorization        |                                       |                  |
   |----------------------->| 1. basicauth (runs before everything) |                  |
   |                        | 2. handle_path /api/*: "/api" removed |                  |
   |                        |    - Sec-Fetch-Site: cross-site -> 403|                  |
   |                        |    - body over 64 KB -> 413           |                  |
   |                        |    - Authorization header dropped     |                  |
   |                        | POST /orders -----------------------> |                  |
   |                        |                                       | rate limit and   |
   |                        |                                       | ceiling -> 429   |
   |                        |                                       | read body (10 s) |
   |                        |                                       | check, price     |
   |                        |                                       | from the menu    |
   |                        |                                       | INSERT + status  |
   |                        |                                       | log row -------->|
   |                        |                                       | publish to the   |
   |                        |                                       | order streams    |
   |                        | <------------- 200 stored order ------|                  |
   |<-----------------------|                                       |                  |
```

- **The website password gate is a deploy-only layer:** `deploy/Caddyfile` and
  `deploy/docker/Caddyfile` put `basicauth` (`(demo_gate)`, `import demo_gate`) in front of
  **both** hosts and everything they serve, including `/api/*` and the stream; the local
  `dev/Caddyfile` has no gate (and no cross-site guard and no `header_up -Authorization`).
- The gate is one shared username and password for everyone, not a login per person. Its two
  values come from environment variables of the Caddy service (names: `FOOD_ORDERS_AUTH_USER`,
  `FOOD_ORDERS_AUTH_HASH`). With both unset every request gets 401.
- The 64 KB limit is `request_body { max_size 64KB }` in every Caddyfile and
  `client_max_body_size 64k;` in `dev/nginx.conf`, on `/api/*` only. **The backend relies on the
  proxy for it**, which is why nothing may reach port 3000 except the proxy (section 4).
- The steps inside the backend are only named here; `03-backend-architecture.md` explains them.
  The rate limit, ceiling, body deadline and menu pricing are **[Shipped]** in the backend (see
  section 7).

Checked against: `lib/shared/api/order_api_client.dart` (`_baseUrl`, `placeOrder`),
`deploy/Caddyfile` (`(demo_gate)`, `handle_path /api/*`, `@xsite`, `request_body`,
`header_up -Authorization`, the comment on directive order), `deploy/docker/Caddyfile`
(`backend:3000`), `dev/Caddyfile`, `dev/nginx.conf`, `backend/lib/orders_api.dart`
(`router.post('/orders')`, `_createOrder` path: `_readJsonObject(...).timeout`, `_priceFromMenu`,
`via: 'create'`, `_publish`; `corsHeaders()`), `backend/lib/order_limits.dart`
(`defaultBodyReadTimeout`), `backend/lib/menu_api.dart` (`corsHeaders()`).

## 3. Live updates (SSE)

Every change to an order (a new order, a staff status change, a payment route, the expiry sweep) is
written to SQLite and then pushed to one in-memory broadcast stream inside `OrdersApi`. Each open
stream connection gets it as one `data:` line.

```text
 staff PATCH / payment route / POST /orders / 15 s expiry sweep
         |
         v
 OrdersApi: UPDATE or INSERT in orders.db, then _publish(id) -> _events (broadcast)
         |
         +--> GET /orders/stream     staff session only: every order
         +--> GET /my-orders/stream  X-Order-Keys: only the listed orders
         |      [Planned] no app reads it yet (order-privacy-shared-client,
         |      order-privacy-customer-state); the client below reads only /orders/stream
         |
         |   _serveSse: req.hijack() -> raw socket, the response is written by hand:
         |     "HTTP/1.1 200 OK" + "Content-Type: text/event-stream" ...
         |     ": connected"          once, at the start
         |     "data: {order JSON}"   once per change
         |     ": ping"               every 30 s (keeps proxies from closing the line)
         v
 Caddy  (deploy: reverse_proxy with flush_interval -1, nothing buffered or gzipped)
 nginx  (dev alternative: proxy_buffering off, proxy_read_timeout 1h)
 Caddy  (dev/Caddyfile: plain reverse_proxy, no flush_interval set)
         |
         v
 OrderApiClient.streamUpdates()   (lib/shared/api/order_api_client.dart)
   package:http streaming: http.Request('GET', /api/orders/stream) + client.send,
   NOT the browser's EventSource
   - splits the text on blank lines, keeps lines starting "data: ", parses an Order
   - ignores ": connected" and ": ping"; skips one unreadable event and carries on
   - not 200 or an error: wait 2 s, connect again (forever)
   - a clean end of the stream (e.g. the server ends it when the session ends):
     connect again at once
   - TODAY: it sends no X-Staff-Session, so the backend answers 401 (403 when staff
     routes are disabled) and the client retries every 2 s (section 7)
         |
         v
 OrderRepository._merge(order) -> notifyListeners()   (lib/shared/api/order_repository.dart)
         |
         v
 the page's ListenableBuilder rebuilds (orders screen, customer banner)
```

**Why `request.hijack()`:** the first version returned the stream as a normal shelf `Response`
with `text/event-stream` headers. The headers arrived but the body never did: zero bytes, the
connection stayed open, no events (seen with curl straight to the backend and through Caddy, so
not a proxy problem). Hijacking hands the handler the raw socket, so it writes the HTTP head and
each event itself, and that works. **The cost:** a hijacked response skips the whole shelf
middleware chain. So `logRequests()` only records the `GET` with a trivial duration, the
`no_sniff` header is not added (the stream only ever sends `text/event-stream`), and the CORS
header is written by hand. The checks that must happen (the staff session on `/orders/stream`; the
keys and caps on `/my-orders/stream`) run **before** the hijack, so a refusal is a normal HTTP
answer. The staff stream also re-checks its session before each event and each ping and closes
when the session has ended **[Shipped]**.

Checked against: `backend/lib/orders_api.dart` (`_events`, `_publish`, `router.get('/orders/stream')`,
`router.get('/my-orders/stream')`, `_serveSse` and its comment, `defaultSsePingInterval`),
`backend/lib/no_sniff.dart` (comment), `backend/bin/server.dart` (`logRequests`, `noSniff`),
`lib/shared/api/order_api_client.dart` (`streamUpdates`), `lib/shared/api/order_repository.dart`
(`init`, `_merge`), `deploy/Caddyfile` (`flush_interval -1`, `encode @static`), `dev/nginx.conf`,
`docs/journey.md` 7a (history), `CLAUDE.md` "Why SSE uses `request.hijack()`".

## 4. Deployment topology (the server)

There are two ways to run it on a server. **Pick one per machine**: both want ports 80 and 443.
Nothing here has been run on a real server by an agent; `docs/deploy.md` is the step-by-step guide
and marks every step unverified until the owner does it.

### 4a. systemd path (`docs/deploy.md` sections 5 to 7)

```text
                            internet
                               |   ufw allows only 22/tcp (SSH), 80/tcp, 443/tcp
                               v
+--------------------------------- VM (systemd path) ---------------------------------+
|                                                                                     |
|  Caddy (apt package, service "caddy")      config: /etc/caddy/Caddyfile             |
|    env file: /etc/caddy/food-orders-auth.env   (loaded by a systemd drop-in)        |
|    customer.example.com          restaurant.example.com     (HTTPS, auto certs)     |
|      basicauth gate on everything                                                   |
|      /api/*  strip /api, cross-site 403, 64 KB, drop Authorization                  |
|              -> localhost:3000                                                      |
|      else    files from /var/www/food-orders/customer   or .../restaurant           |
|                                                                                     |
|  food-orders-backend.service   (user food-orders; unit file from deploy/)           |
|    /opt/food-orders/bundle/bin/server   listens on 127.0.0.1:3000 ONLY              |
|    env file: /etc/food-orders/backend.env                                           |
|    ORDERS_DB  = /var/lib/food-orders/orders.db                                      |
|    IMAGES_DIR = /var/lib/food-orders/images    (read-only to the service)           |
|                                                                                     |
|  backups: /opt/food-orders/backup.sh  ->  /var/lib/food-orders/backups/             |
|           (orders-DATE.db + images-DATE.tar.gz, last 14 pairs)                      |
+-------------------------------------------------------------------------------------+
```

- Caddy is the apt package. The backend is built **on the VM** with `dart build cli` into a bundle
  (`bin/server` plus `lib/*.so`) installed in `/opt/food-orders/bundle`, root-owned and read-only
  to the service.
- Data: `/var/lib/food-orders/` (folder mode 700, user `food-orders`) holds `orders.db`,
  `images/` and `backups/`.
- Secret files (names only): `/etc/food-orders/backend.env` (the staff ID and password, plus the
  optional shop, bank and QR-picture settings) and `/etc/caddy/food-orders-auth.env` (the gate's
  user and password hash), both mode 600.
- The backend binds `127.0.0.1` because `bin/server.dart` defaults to loopback and the unit does
  **not** set `BIND_ADDRESS`. Never add `BIND_ADDRESS=0.0.0.0` on this path.

### 4b. Docker path (`docs/deploy.md` section 11a)

```text
                            internet
                               |   ufw allows 22, 80, 443 -- but Docker-published ports
                               |   BYPASS ufw; only 80 and 443 are ever published
                               v
+------------------------------- VM (Docker path) ------------------------------------+
|  source: /opt/food-orders-src   (backend/, deploy/, .dockerignore; rsync'ed, root)  |
|  Compose project "food-orders"  (deploy/docker/compose.yaml)                        |
|                                                                                     |
|  +-- caddy  (image caddy:2.6.2) ----------------------------------------------+     |
|  |  ports 80:80, 443:443  (the ONLY published ports)                          |     |
|  |  env_file /etc/food-orders/caddy.env   Caddyfile: deploy/docker/Caddyfile  |     |
|  |  /srv/customer   <- /var/www/food-orders/customer    (read-only mount)     |     |
|  |  /srv/restaurant <- /var/www/food-orders/restaurant  (read-only mount)     |     |
|  |  /data   <- named volume caddy_data   (certificates: must persist)         |     |
|  |  /config <- named volume caddy_config                                      |     |
|  |  basicauth gate; /api/* -> backend:3000                                    |     |
|  +-----------------------------------+----------------------------------------+     |
|                                      | private Compose network                      |
|  +-- backend ------------------------+----------------------------------------+     |
|  |  built from backend/Dockerfile, runs as uid 10001                          |     |
|  |  NO ports:, NO host networking; listens 0.0.0.0:3000 inside the container  |     |
|  |  env_file /etc/food-orders/backend.env                                     |     |
|  |  /data <- /var/lib/food-orders/data   (orders.db and images/)              |     |
|  +----------------------------------------------------------------------------+     |
|                                                                                     |
|  +-- backup  (profile "tools", one-shot, network_mode: none) -----------------+     |
|  |  runs deploy/backup.sh: /data -> /backups <- /var/lib/food-orders/backups  |     |
|  +----------------------------------------------------------------------------+     |
+-------------------------------------------------------------------------------------+
```

- The `backend` image sets `BIND_ADDRESS=0.0.0.0` (the Caddy container can't reach a loopback-only
  server). That is safe **only** because the `backend` service has no `ports:` and no host
  networking: the 64 KB limit, the gate and the cross-site guard all live in Caddy, so a published
  3000 would skip all three.
- The `backup` service is never started by `docker compose up` (profile `tools`) and has no
  network, so it can't reach `backend:3000` around Caddy.
- Secret files (names only): `/etc/food-orders/backend.env` and `/etc/food-orders/caddy.env`
  (mode 600, root). `env_file` values show in `docker inspect`, so membership of the `docker`
  group is root-equivalent.
- `caddy_data` holds the certificates; `docker compose down -v` would delete it.

### 4c. The two paths side by side

This table repeats `docs/deploy.md` 11a.1:

| | systemd path (sections 5 to 7) | Docker path (this section) |
|---|---|---|
| Caddy | apt package, runs as a service | stock image `caddy:2.6.2` in a container |
| Backend | built on the VM with `dart build cli`, run by systemd | image built on the VM from `backend/Dockerfile`, run by Compose |
| Needs on the VM | Caddy and the Dart SDK | Docker Engine only |
| Data folder | `/var/lib/food-orders/` (user `food-orders`) | `/var/lib/food-orders/data/` (uid 10001) |
| Secrets | `/etc/food-orders/backend.env`, `/etc/caddy/food-orders-auth.env` | `/etc/food-orders/backend.env`, `/etc/food-orders/caddy.env` |

### 4d. Exposure rules that hold on both paths

- **Only 22 (SSH), 80 and 443 are open.** `ufw` allows those three and nothing else.
- **Port 3000 is never opened and never published.** systemd: the backend listens on
  `127.0.0.1` only. Docker: the backend service has no `ports:`. Never `ufw allow 3000`, never
  `-p 3000:3000`, `docker run -P` or `network_mode: host` for the backend.
- **Docker-published ports bypass `ufw`.** Docker's own firewall rules run before `ufw`'s, so
  `ufw status` showing 22, 80 and 443 does **not** prove 3000 is closed on the Docker path. The
  protection is that nothing publishes it; the check is a request from another network
  (`docs/deploy.md` 11a.7).
- **The images folder is public and must never be the data folder.** `GET /images/{file}` serves
  any regular file in it whose name looks like a picture, without looking inside, so a renamed
  database backup would be served. On both paths it is the sub-folder `images/` of the data
  folder (`/var/lib/food-orders/images`, `/var/lib/food-orders/data/images` = `/data/images`),
  never the data folder itself, and never a place for backups.
- **Who can write the images folder can swap the payment QR picture.** systemd: the folder is
  owned by the service user `food-orders` (mode 700); the backend is kept read-only only by the
  unit's `ReadOnlyPaths=`, and the owner copies files in with `sudo`. Docker: inside the `/data`
  mount, which the backend must be able to write (for `orders.db`), so the container could write
  it too; a separate read-only images mount is not set up (`docs/deploy.md` 11a.11).
- **The web builds are plain files, not containers.** On both paths Caddy serves
  `/var/www/food-orders/customer` and `/var/www/food-orders/restaurant` from disk.

Checked against: `deploy/Caddyfile`, `deploy/docker/Caddyfile`, `deploy/docker/compose.yaml`
(`backend`, `caddy`, `backup`, `volumes:`), `deploy/docker/backend.env.example` and
`deploy/docker/caddy.env.example` (variable names only), `deploy/food-orders-backend.service`
(`ExecStart`, `Environment=`, `EnvironmentFile=`, `ReadOnlyPaths=`, no `BIND_ADDRESS`),
`deploy/build.sh`, `deploy/backup.sh` (defaults, `KEEP`), `backend/Dockerfile` (`ENV`,
`USER 10001`, `EXPOSE 3000`), `backend/.dockerignore`, `backend/bin/server.dart` (bind address),
`backend/lib/images_api.dart` (`maxImageBytes`, the regular-file check; no content check),
`docs/deploy.md` 2, 4.2, 5.3 to 5.8, 9, 11a.1 to 11a.4, 11a.7, 11a.11, 11b.1.

## 5. Local dev topology (the laptop)

```text
+------------------------------------ laptop ----------------------------------------+
|  /etc/hosts: customer.local and restaurant.local -> 127.0.0.1                      |
|                                                                                    |
|  browser --> :80  Caddy service (config copied from dev/Caddyfile)                 |
|                   plain http, auto_https off, NO password gate                     |
|     customer.local    /api/* -> strip /api, 64 KB -> localhost:3000                |
|                       else   -> localhost:8080  (flutter run lib/customer/...)     |
|     restaurant.local  /api/* -> strip /api, 64 KB -> localhost:3000                |
|                       else   -> localhost:8081  (flutter run lib/restaurant/...)   |
|     (optional instead of Caddy: nginx with dev/nginx.conf, same routes)            |
|                                                                                    |
|  backend: dart run bin/server.dart     listens on 127.0.0.1:3000 only              |
|     backend/data/orders.db, backend/data/images/   (git-ignored)                   |
|                                                                                    |
|  mDNS: food-orders-mdns@customer.local, food-orders-mdns@restaurant.local          |
|     (template unit dev/food-orders-mdns@.service -> root-owned copy of             |
|      dev/mdns-publish.sh in /usr/local/lib/food-orders/ ->                         |
|      avahi-publish: name -> the laptop's LAN address, read once at start)          |
+--------------------------------------^---------------------------------------------+
                                       | port 80 over the wifi
                          phone on the same wifi: http://customer.local
```

- **Names:** the laptop resolves `customer.local` and `restaurant.local` from `/etc/hosts`.
  Phones on the same wifi resolve them over mDNS: the template unit runs a root-owned copy of `dev/mdns-publish.sh`
  (installed in `/usr/local/lib/food-orders/`, as a non-root dynamic user) once per name, which publishes it with `avahi-publish` at the laptop's LAN address. iOS resolves
  `.local` names natively; Android Chrome is described as unreliable.
- **Gotcha:** the LAN address is read once, when the unit starts. After changing wifi networks,
  restart the mDNS units or phones get the old address.
- **No gate locally:** `dev/Caddyfile` and `dev/nginx.conf` have no password, no cross-site guard
  and no HTTPS. Anyone on the same wifi who can reach port 80 can use both apps; the backend
  itself stays on `127.0.0.1` (unless `BIND_ADDRESS` is set; never set it on the laptop), so the
  64 KB limit can't be skipped.
- **The split view** (`lib/dev/demo.dart`, port 8082) is not routed by `dev/Caddyfile` (no host
  for it), while its own comment says it must be served where the `/api` proxy exists. Whether it
  reaches the backend when opened as `http://localhost:8082` is unverified.
- Commands: the `local-ops` skill and `docs/runbook-local.md` sections 1, 5 and 9.

Checked against: `dev/Caddyfile`, `dev/nginx.conf`, `dev/mdns-publish.sh`,
`dev/food-orders-mdns@.service`, `backend/bin/server.dart` (`ORDERS_DB` default, `imagesDirPath`,
bind address), `lib/dev/demo.dart` (comment), `.claude/skills/local-ops/SKILL.md` ("Local domains",
"Reverse proxy", "Mobile access on the same wifi"), `docs/runbook-local.md` 1, 5, 9.

## 6. Where things live

| Repo path | What it is | Where it ends up |
|---|---|---|
| `lib/customer/` | Customer app source | Compiled by `deploy/build.sh` into `build/customer`, copied to `/var/www/food-orders/customer` on the server (Docker: mounted read-only at `/srv/customer` in the Caddy container); **runs in the customer's browser** |
| `lib/restaurant/` | Restaurant app source | Same, as `build/restaurant` and `/var/www/food-orders/restaurant` (`/srv/restaurant`); runs in the staff browser |
| `lib/shared/` | Code both apps use | Compiled into **both** web builds; never shipped on its own |
| `lib/dev/` | The split view | Laptop only; `deploy/build.sh` never builds it |
| `backend/` | The Dart server, its tests and its `Dockerfile` | systemd: built on the server into `/opt/food-orders/bundle`; Docker: built into the `backend` image from `/opt/food-orders-src/backend` (`.dockerignore` keeps `data/`, secrets and `test/` out). Its data lives on the server's disk (`/var/lib/food-orders/...`), not in the repo |
| `deploy/` | Server files: `Caddyfile`, `food-orders-backend.service`, `build.sh`, `backup.sh` | `Caddyfile` to `/etc/caddy/Caddyfile`, the unit to `/etc/systemd/system/`, `backup.sh` to `/opt/food-orders/backup.sh`; `build.sh` runs on the laptop |
| `deploy/docker/` | The Compose stack: `compose.yaml`, its `Caddyfile`, `backup.Dockerfile`, two `*.env.example` files (names and fake values) | Copied to `/opt/food-orders-src/deploy/docker/` and run by `docker compose`; the `Caddyfile` is mounted read-only into the Caddy container. The real env files live in `/etc/food-orders/`, never in the repo |
| `dev/` | Laptop proxy and mDNS files | Laptop only: `dev/Caddyfile` copied to the laptop's `/etc/caddy/Caddyfile`, the mDNS unit to the laptop's systemd |
| `web/` | `index.html`, `manifest.json`, icons | Copied into each web build by `flutter build web`, so it ends up in the browser |
| `docs/` | Guides, task cards, reviews, these design docs | Repo only |
| `test/` | Flutter app tests | Repo and CI only (`make test`); never shipped |

Checked against: `deploy/build.sh`, `deploy/Caddyfile` (`root`), `deploy/docker/compose.yaml`
(mounts), `deploy/food-orders-backend.service` (comment), `backend/.dockerignore`,
`docs/deploy.md` 5.4, 5.7, 5.8, 11a.1, 11a.5, `.claude/skills/local-ops/SKILL.md`, folder listings
of `web/` and `test/`.

## 7. Shipped in the backend, planned in the apps and the proxy

The "public customer site" work (card map: `docs/tasks/done/public-site-contract.md`, section
"Card map") is half done. **The pictures in sections 1 to 5 are still the current proxy layout:
the website password gate is on both hosts and both proxies forward all of `/api/*`.**

**[Shipped] in the backend** (cards in `docs/tasks/done/`):

- `menu-db3-backend-pricing`: every line and topping is priced (and named) from the menu, not
  from what the client sent (`_priceFromMenu` in `backend/lib/orders_api.dart`).
- `order-key-backend`: `POST /orders` returns a per-order `customerKey`; only its SHA-256 is stored
  (schema step 13, `orders.customer_key_hash`, `backend/lib/database.dart`;
  `backend/lib/order_keys.dart`). `GET /my-orders` and `GET /my-orders/stream` read orders by
  `X-Order-Keys`; `switch-to-cash`, `renew-payment` and `payment-qr` need `X-Order-Key`
  (`_keyOpens`) and answer 404 without it.
- `staff-orders-feed-backend`: `GET /orders` and `GET /orders/stream` need a staff session
  (`StaffGate.checkSessionOnly` in `backend/lib/staff_gate.dart`); the staff stream closes when the
  session ends (`isLiveSession`, checked in `_serveSse`).
- `order-abuse-limits-backend`: per-client rate limit (20 per 10 minutes), global ceiling (60 per
  10 minutes), unpaid static-transfer caps (30 total, 5 per client), a 10-second body deadline
  answered with 400 (`backend/lib/order_limits.dart`), and `TRUSTED_PROXIES`, which says whose
  `X-Forwarded-For` is believed, default `127.0.0.1` and `::1` (`backend/lib/client_address.dart`).

**What that means today, before the app cards ship:** `OrderApiClient.fetchOrders` and
`streamUpdates` send no `X-Staff-Session`, so both apps' order list gets 401 (403 when staff
routes are disabled) and their live stream gets 401 and retries every 2 seconds. The customer app
sends no `X-Order-Key`, so its payment routes get 404. Placing an order still reaches the backend.
In the Docker stack the Caddy container is not a trusted proxy yet, so (by the code in
`client_address.dart`) every customer counts as Caddy's address and shares one rate-limit bucket:
the whole shop could take only 20 orders per 10 minutes and hold 5 unpaid transfer orders, and one
device sending 20 requests would block ordering for everyone. **Do not let the Docker path take
real traffic until `order-abuse-limits-deploy-config` ships.**

```text
+-- [Planned] not in the code yet ----------------------------------------------------+
|                                                                                     |
|  Apps:   order-privacy-shared-client, order-privacy-customer-state,                 |
|          order-privacy-customer-pages, order-privacy-restaurant-feed,               |
|          public-site-customer-cart-errors, public-site-l10n-strings                 |
|          -> the restaurant sends its staff session for the order list and stream;   |
|             the customer keeps its per-order keys and reads only /my-orders*.       |
|  Proxy:  order-abuse-limits-deploy-config  -> Docker: fixed Caddy address and       |
|                                               TRUSTED_PROXIES to match              |
|          public-site-customer-api-allowlist -> the customer host forwards only the  |
|                                               customer routes                       |
|          public-site-remove-customer-gate  -> the password gate comes off the       |
|                                               customer host, LAST                   |
|  Docs:   public-site-docs                                                           |
|                                                                                     |
|  The restaurant host keeps its gate (decision PS-18).                               |
+-------------------------------------------------------------------------------------+
```

None of the planned proxy changes is drawn as current above. When they ship, sections 2, 4 and 7
of this file need updating.

Checked against: `docs/tasks/done/` (listing: `menu-db3-backend-pricing.md`,
`order-key-backend.md`, `staff-orders-feed-backend.md`, `order-abuse-limits-backend.md`,
`public-site-contract.md`), `docs/tasks/` (the planned cards above),
`backend/lib/orders_api.dart` (`_priceFromMenu`, `_keyOpens`, `router.get('/orders')`,
`router.get('/orders/stream')`, `router.get('/my-orders')`, `router.get('/my-orders/stream')`),
`backend/lib/staff_gate.dart` (`checkSessionOnly`), `backend/lib/order_keys.dart`,
`backend/lib/order_limits.dart` (defaults), `backend/lib/client_address.dart`
(`defaultTrustedProxies`, `bucketKeyOf`), `backend/lib/database.dart` (step 13),
`lib/shared/api/order_api_client.dart` (`fetchOrders`, `streamUpdates`, `_paymentCall`),
`deploy/Caddyfile`, `deploy/docker/Caddyfile`, `deploy/docker/compose.yaml`,
`docs/tasks/order-abuse-limits-deploy-config.md`.

## 8. Common questions

**What is the front end and what is the backend?** The front end is the two Flutter web apps
(`lib/customer/`, `lib/restaurant/`, plus `lib/shared/`). They are compiled to JavaScript and
files, and they **run in the browser** of the phone or tablet. The backend is `backend/`: one Dart
program on the server that answers `/api/*`, keeps the orders and the menu in the SQLite file and
pushes live updates. The browser never talks to the database; it only talks to Caddy, which
forwards `/api/*` to the backend.

**Why is `backend/Dockerfile` in `backend/` but the compose stack in `deploy/docker/`?** The
Dockerfile builds only the backend, and Docker's build context is the folder it can see: Compose
builds it with `context: ../../backend`, so the Dockerfile and `backend/.dockerignore` sit there.
The compose stack is more than the backend: it also runs the Caddy container (with its own
`Caddyfile` and the two web-build mounts) and the one-shot `backup` job (built from the repo root
so it can copy `deploy/backup.sh`). It is deployment glue, so it lives with the other deploy files.

**Where do the web builds live on the server, and are they containers?** In
`/var/www/food-orders/customer` and `/var/www/food-orders/restaurant`. They are **plain static
files** (`index.html`, `main.dart.js`, assets), built on the laptop by `deploy/build.sh` and
copied with `rsync`. They are not containers: on the systemd path Caddy reads them from disk, and
on the Docker path the stock Caddy container reads the same two folders through read-only mounts.
A web-only release needs no restart.

Checked against: `deploy/docker/compose.yaml` (`build: context`, the `backup` service's
`context: ../..` and `dockerfile`), `backend/Dockerfile`, `backend/.dockerignore`,
`deploy/build.sh`, `deploy/Caddyfile` (`root`), `docs/deploy.md` 7.1, 11a.6, 11b.1.
