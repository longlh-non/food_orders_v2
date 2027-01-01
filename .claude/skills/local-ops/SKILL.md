---
name: local-ops
description: >-
  How to run food_orders on the owner's machine: the two Flutter apps, the
  backend, the customer.local / restaurant.local domains, the Caddy or nginx
  proxy, phone access over mDNS, editing the menu (sqlite3, curl, pictures)
  and starting the backend with the shop and bank settings. Use when asked to
  run, serve, proxy or open the apps, or to change the menu by hand. Agents
  print sudo commands for the owner and never run them.
---

# Running food_orders locally (moved from CLAUDE.md)

The owner's own step-by-step runbook is `docs/runbook-local.md`; hosting is
`docs/deploy.md`. Agents never run `sudo`, touch `/etc`, systemd, Caddy,
nginx, avahi or ufw: print the commands for the owner (CLAUDE.md, "Safety
policy").

## Running the apps

Prereq: `export PATH="$HOME/development/flutter/bin:$PATH"` (already in `~/.bashrc`).

```bash
# From project root:
flutter run -t lib/customer/main.dart   -d chrome --web-port=8080
flutter run -t lib/restaurant/main.dart -d chrome --web-port=8081
flutter run -t lib/dev/demo.dart        -d chrome --web-port=8082   # split-view demo
```

VS Code: `.vscode/launch.json` has configs for all three. Press F5, pick one.

Tests: `flutter test`. Analyze: `flutter analyze`.

Owner's step-by-step tasks (start, restart, back up, restore, staff ID and password, shop and bank settings, checks): see `docs/runbook-local.md`.
Putting it on the public internet (free VM, Caddy, backups, release steps): see `docs/deploy.md`.


## Local domains (customer.local / restaurant.local)

One-time setup:

```bash
sudo tee -a /etc/hosts <<< "127.0.0.1  customer.local  restaurant.local"
```

Then launch each app bound to all interfaces (so the custom hostname reaches it):

```bash
flutter run -t lib/customer/main.dart   -d chrome --web-hostname=0.0.0.0 --web-port=8080
flutter run -t lib/restaurant/main.dart -d chrome --web-hostname=0.0.0.0 --web-port=8081
```

Open http://customer.local:8080 and http://restaurant.local:8081.

The port suffix is ugly. The reverse proxy removes it.

## Reverse proxy — current setup (Caddy)

Caddy sits on port 80 and routes by `Host:` header to the right Flutter dev server. The result is clean URLs: `http://customer.local` and `http://restaurant.local` with no port.

Config source of truth: `dev/Caddyfile` (committed with the project). The running systemd Caddy service reads `/etc/caddy/Caddyfile` — so after any edit, sync + reload:

```bash
# Install (one time) — Ubuntu/Debian:
sudo apt install -y caddy

# Copy our config into place and reload:
sudo cp dev/Caddyfile /etc/caddy/Caddyfile
sudo systemctl reload caddy

# Check status / logs:
systemctl is-active caddy
sudo journalctl -u caddy -f
```

The systemd unit runs Caddy as root (which is how it binds :80). Do NOT run `caddy run` manually alongside the service — port 80 can only have one listener.

While Caddy is running, the Flutter apps must be reachable on `localhost:8080` and `localhost:8081` (either `--web-hostname=localhost` or `--web-hostname=0.0.0.0` works — Caddy proxies to `localhost:…`).

## Reverse proxy — migrating to nginx

Owner plans to switch to nginx. The config is already written at `dev/nginx.conf`.

```bash
# Install:
sudo apt install -y nginx

# apt starts a default nginx on :80 — stop it and the Caddy process first:
sudo systemctl stop nginx
sudo systemctl stop caddy

# Run our config in the foreground (keeps logs in /tmp/food_orders_nginx_*.log):
sudo nginx -c $PWD/dev/nginx.conf -p $PWD

# Stop:
sudo nginx -c $PWD/dev/nginx.conf -p $PWD -s stop
```

Both configs refuse request bodies over 64 KB on `/api/*` (see "Size limits" under "Backend"). After editing `dev/Caddyfile`, copy it into place and reload Caddy as shown above.

The nginx config includes the WebSocket `Upgrade` header forwarding, which is required for Flutter's hot-reload channel to work through the proxy. Caddy does this automatically; nginx has to be told.

## Running flutter + proxy together (end-to-end)

Three terminals:

```bash
# Terminal 1 — customer app:
flutter run -t lib/customer/main.dart -d chrome --web-hostname=0.0.0.0 --web-port=8080

# Terminal 2 — restaurant app:
flutter run -t lib/restaurant/main.dart -d chrome --web-hostname=0.0.0.0 --web-port=8081

# Terminal 3 — reverse proxy (pick one):
# Caddy — runs as systemd service, reload after editing dev/Caddyfile:
sudo cp dev/Caddyfile /etc/caddy/Caddyfile && sudo systemctl reload caddy
# nginx — runs in the foreground; stop the systemd Caddy first:
sudo systemctl stop caddy
sudo nginx -c $PWD/dev/nginx.conf -p $PWD
```

Then open http://customer.local and http://restaurant.local in Chrome.


## Running the whole thing end-to-end

Four processes:

```bash
# 1. Backend
cd backend && dart run bin/server.dart

# 2. Customer app
cd .. && flutter run -t lib/customer/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8080

# 3. Restaurant app
flutter run -t lib/restaurant/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8081

# 4. Reverse proxy — Caddy service (reload after editing dev/Caddyfile):
sudo cp dev/Caddyfile /etc/caddy/Caddyfile && sudo systemctl reload caddy
```

Open http://customer.local and http://restaurant.local — place an order on the left, watch it appear on the right.


## Mobile access on the same wifi (iOS)

The two `.local` hostnames are advertised to the LAN via mDNS (Avahi). iOS/Safari resolves them natively — no app, no hosts-file edit on the phone. Android Chrome's `.local` resolution is spotty; iOS is reliable.

Setup (one-time). **Read `dev/mdns-publish.sh` and `dev/food-orders-mdns@.service` (or run `git diff` on them) before the two `sudo install` / `sudo cp` lines below:** the root-owned copy runs with the rights the unit gives it, so anything that edited the repo files as the owner would be installed as root.

```bash
sudo apt install -y avahi-utils
sudo ufw allow 80/tcp
sudo install -d -m 755 -o root -g root /usr/local/lib/food-orders
sudo install -m 755 -o root -g root dev/mdns-publish.sh /usr/local/lib/food-orders/mdns-publish.sh
sudo cp dev/food-orders-mdns@.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now 'food-orders-mdns@customer.local' 'food-orders-mdns@restaurant.local'
```

Pieces:
- `dev/mdns-publish.sh` — resolves the primary LAN IP at runtime and calls `avahi-publish -a -R <name> <ip>`. The repo file is only the source: the service runs the root-owned copy at `/usr/local/lib/food-orders/mdns-publish.sh`.
- `dev/food-orders-mdns@.service` — systemd template; one instance per alias. It runs as a dynamic non-root user with sandbox options, so nothing a normal user can edit is run as root.

**After changing `dev/mdns-publish.sh`, copy it again** (the service no longer reads the repo copy; this is the price of the safer layout), then restart:

```bash
sudo install -m 755 -o root -g root dev/mdns-publish.sh /usr/local/lib/food-orders/mdns-publish.sh
sudo systemctl restart 'food-orders-mdns@*'
```

Migrating an old install (unit that ran the script from a home folder): `sudo systemctl disable --now 'food-orders-mdns@customer.local' 'food-orders-mdns@restaurant.local'`, run the install lines above (the last one, `enable --now`, starts both).

Owner check (unverified until done): `ps -o user= -C avahi-publish` should not print `root`. If avahi refuses the publish from the dynamic user, replace `DynamicUser=yes` in the unit with root (delete that line) and keep all the other options.

Verify from the laptop:

```bash
avahi-resolve -n customer.local
# → customer.local  192.168.1.X
```

On the phone (same wifi): open `http://customer.local` in Safari. If it resolves but Caddy serves a connection error, check `sudo ufw status` — port 80 must be allowed.

Changing wifi networks: the published IP is read once at service start. Restart to pick up the new address:

```bash
sudo systemctl restart 'food-orders-mdns@*'
```


## Backend

Run it:

```bash
export PATH="$HOME/development/flutter/bin:$PATH"   # for `dart` binary
cd backend
dart pub get                                        # one-time
dart run bin/server.dart                            # listens on localhost:3000, data in backend/data/orders.db
```


## Editing the menu

Editing the menu: price and sold-out have an editing screen in the restaurant app; **adding** an item works now with `curl` (`POST /menu`, see below) and will work from the restaurant app once its add form lands (that screen does not exist yet); renaming and deleting still need the `sqlite3` CLI. Install it once with `sudo apt install sqlite3`, then:

```bash
# look
sqlite3 backend/data/orders.db "SELECT id, name, price, category, allow_toppings FROM menu_items"
sqlite3 backend/data/orders.db "SELECT * FROM toppings"
# change a price (VND, whole number)
sqlite3 backend/data/orders.db "UPDATE menu_items SET price = 27000 WHERE id = 'xoi-thit'"
# add an item (category: 'food' Đồ ăn, 'snack' Ăn nhẹ, 'drink' Đồ uống, 'nibble' Ăn vặt)
sqlite3 backend/data/orders.db "INSERT INTO menu_items (id, name, description, price, category, allow_toppings) VALUES ('xoi-ga', 'Xôi gà', '', 30000, 'food', 1)"
sqlite3 backend/data/orders.db "INSERT INTO menu_items (id, name, description, price, category, allow_toppings) VALUES ('nuoc-cam', 'Nước cam', '', 20000, 'drink', 0)"
# Ăn vặt (example name and price: use your own)
sqlite3 backend/data/orders.db "INSERT INTO menu_items (id, name, description, price, category, allow_toppings) VALUES ('khoai-lang-nuong', 'Khoai lang nướng', '', 15000, 'nibble', 0)"
# move an existing item to Ăn vặt
sqlite3 backend/data/orders.db "UPDATE menu_items SET category = 'nibble', allow_toppings = 0 WHERE id = 'trung-ngai-cuu'"
# a dish that takes no toppings
sqlite3 backend/data/orders.db "UPDATE menu_items SET allow_toppings = 0 WHERE id = 'xoi-ruoc'"
# toppings: add, re-price, remove (then fix the matching an-nhe-* snack too)
sqlite3 backend/data/orders.db "INSERT INTO toppings (id, name, price) VALUES ('pate', 'Thêm pate', 8000)"
sqlite3 backend/data/orders.db "UPDATE toppings SET price = 11000 WHERE id = 'cha'"
sqlite3 backend/data/orders.db "DELETE FROM toppings WHERE id = 'pate'"
# remove an item
sqlite3 backend/data/orders.db "DELETE FROM menu_items WHERE id = 'nuoc-cam'"
# give an item a picture, or remove it (file name only, see below)
sqlite3 backend/data/orders.db "UPDATE menu_items SET image = 'xoi-thit.webp' WHERE id = 'xoi-thit'"
sqlite3 backend/data/orders.db "UPDATE menu_items SET image = NULL WHERE id = 'xoi-thit'"
# mark an item sold out (0), or available again (1)
sqlite3 backend/data/orders.db "UPDATE menu_items SET available = 0 WHERE id = 'tra-da'"
sqlite3 backend/data/orders.db "UPDATE menu_items SET available = 1 WHERE id = 'tra-da'"
```

- **Translated names:** in other languages the customer app shows a translation under the Vietnamese name, from the table `menu_name_translations`. A renamed or new item has none until it is added: commands in `docs/runbook-local.md`, section 3c.
- **Picture names:** lowercase letters, digits and `-` only, ending in `.jpg`, `.jpeg`, `.png` or `.webp`. An iPhone photo called `IMG_1234.JPG` must be renamed first, e.g. to `xoi-thit.jpg`. The table refuses names with `/`, spaces, capitals or `%`. A name that breaks the rule in another way (e.g. `.gif`) is returned as `null`, so no picture shows.
- **Adding a picture:** copy the file into the images folder, then set the name. The folder is public: only public pictures go in it, never the data folder or a database backup (the route does not check content).
  - The folder is `backend/data/images/` by default (git-ignored, created when the backend starts). `IMAGES_DIR=/path` overrides it; a built binary must set it (like `ORDERS_DB`). The backend is built with `dart build cli`, not `dart compile exe`, which refuses the `sqlite3` build hook: see `docs/deploy.md`.
  - Example: `cp ~/Pictures/xoi-thit.webp backend/data/images/`, then run the `sqlite3` UPDATE above.
  - Check it at `http://customer.local/api/images/xoi-thit.webp`.
  - The name alone shows nothing until the file is in the folder.
- **Size and format:** use webp or jpg, about 800 px wide, ideally under 200 KB; the tile crops to fit. Only `.jpg`, `.jpeg`, `.png` and `.webp` are served (no `.svg` or `.gif`), and files over 1 MiB are refused. The server doesn't resize.
- **Changing a photo:** browsers may keep showing the old picture for up to 5 minutes. To change it straight away, save the new photo under a **new file name** and update `image`.
- **There's no upload screen.** The pictures are real data like the database: back up the folder together with `orders.db`.

- **The CLI edits the same file that holds the orders.** Before bigger edits, make a dated backup (see the backup bullet above), with the backend stopped or using `.backup`.
- **Price and sold-out can also be changed over HTTP** by staff, with the staff ID and password, without the `sqlite3` CLI. Example: `curl -X PATCH -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" -H 'Content-Type: application/json' -d '{"available": false}' http://customer.local/api/menu/tra-da`. While curl runs, other users on the same machine can see its arguments (`ps`), and so the password. That's fine on your own laptop; on a shared machine, put the header in a file and use `curl -H @file`.
  - The restaurant app has a screen for price and sold-out.
  - Adding an item over HTTP: `POST /menu` (same headers; `-d '{"name": "Xôi lá cẩm", "price": 30000, "category": "food", "allowToppings": true}'`, the `curl -H @file` advice above applies).
  - Renaming or deleting items still needs `sqlite3`.
  - A price change doesn't touch carts that are already open: until MENU-DB3, the server trusts the price an order sends.
- **Keep ids stable.** Other code and future features refer to items by id.
- **What the tables refuse:** a price that isn't a number, is negative, or is absurdly large (it blocks Infinity); binary data as a name or description; a category other than `food`, `snack`, `drink` or `nibble`; an `allow_toppings` other than 0 or 1; an `image` with characters other than lowercase letters, digits, `-` and `.`, or shorter than 5 or longer than 80 characters; an `available` other than 0 or 1. A number typed as a name is simply stored as text.
- **While you edit,** the backend waits up to 2 s for your write to finish, instead of failing a request.
- **Past orders don't change.** Each order stores its own item names and prices.
- **Starting items:** the seed lists in `database.dart` (`seedMenu`, `seedToppings`) only affect a brand-new database. To change your real menu, use the commands above.
- The `sqlite3` Dart package needs no system library. On the first build it downloads a precompiled SQLite from the package's GitHub release (`sqlite3-3.9.1`) and checks it against a SHA-256 hash shipped inside the package. So the first `dart test` or `dart run` needs network access.


## Starting the backend with the shop and bank settings

- **Start command** (the values below are fake placeholders; type your own at the prompts, so they stay out of your shell history):

```bash
cd backend
read -r STAFF_ID && read -rs STAFF_PASSWORD && export STAFF_ID STAFF_PASSWORD
for v in SHOP_NAME SHOP_TAX_CODE SHOP_ADDRESS SHOP_LOCATION SHOP_REPRESENTATIVE \
         BANK_BIN BANK_ACCOUNT BANK_ACCOUNT_NAME BANK_NAME STATIC_QR_IMAGE; do
  read -r -p "$v: " "$v" && export "$v"
done
dart run bin/server.dart
# Example answers (fake): SHOP_NAME = Example Shop, SHOP_TAX_CODE = 0000000000,
# SHOP_ADDRESS = 1 Example Street, SHOP_LOCATION = 1 Example Street,
# SHOP_REPRESENTATIVE = Example Person, BANK_BIN = 000000,
# BANK_ACCOUNT = 000000000, BANK_ACCOUNT_NAME = EXAMPLE PERSON, BANK_NAME = Example Bank, STATIC_QR_IMAGE = qr-shop.png (a file you copied into backend/data/images/)
```

