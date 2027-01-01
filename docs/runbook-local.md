# Runbook: running food_orders on your own machine

Every task you do by hand, in one place: start, restart, back up, upgrade, configure, check. Commands are copy-paste. Run them from the project folder (`~/flutter_projects/food_orders`) unless a step says otherwise.

- `CLAUDE.md` stays the full reference (API, order rules, menu examples). This page links to it instead of repeating long parts.
- The hosted server (VM) has its own guide: `docs/deploy.md`.

Prerequisite in every new terminal (already in `~/.bashrc`):

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
```

---

## 1. Start everything

Four processes, each in its own terminal, in this order.

**1. Backend** (port 3000; it stores orders and the menu):

```bash
cd backend
dart pub get                       # first time, or after backend/pubspec.yaml changes
read -r STAFF_ID && read -rs STAFF_PASSWORD && export STAFF_ID STAFF_PASSWORD && dart run bin/server.dart
```

- It waits for two lines: type the staff ID and press Enter, then the staff password and press Enter. The ID is shown as you type; the password isn't (see section 4).
- To start without staff editing, just run `dart run bin/server.dart`.
- It prints where the database and pictures are, whether staff routes are `enabled` or `disabled`, and whether the shop details for reports, the old bank transfer and the QR-image transfer (`static QR transfer`) are `enabled` or `disabled`.
- For "Chuyển khoản" and the summary report it also needs the shop and payment settings: see sections 4a and 4e. Without them the app still works with cash only.

**2. Customer app** (port 8080):

```bash
flutter run -t lib/customer/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8080
```

**3. Restaurant app** (port 8081):

```bash
flutter run -t lib/restaurant/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8081
```

**4. Reverse proxy.** Caddy runs as a system service, so there's nothing to start each time. Check it's up with `systemctl is-active caddy`. Only after editing `dev/Caddyfile`, reload it (section 2).

Then open http://customer.local and http://restaurant.local.

**Split-screen demo** (optional; the customer app on the left and the restaurant app on the right, sharing one state):

```bash
flutter run -t lib/dev/demo.dart -d chrome --web-port=8082
```

Why this order: the apps load the menu and orders from the backend when they open.
- **Backend not up yet:** the customer menu shows "Không tải được thực đơn" with **Thử lại** (retry). The live order stream reconnects by itself every few seconds.
- **Once the backend is up:** tap Retry or reload the page.

---

## 2. Restart or reload after a change

| I changed… | So I do… |
|---|---|
| Flutter code (`lib/`) | In that app's `flutter run` terminal press **`R`** (hot restart), then hard-refresh the page (**Ctrl+Shift+R**; on iPhone, reload). If the page doesn't change, press **`q`** and start the app again. |
| Backend code (`backend/`) | Stop the backend (**Ctrl+C**) and start it again (section 1). There is no hot reload for the backend. **Always restart after backend code changes:** a backend left running with old code once refused every new order (400). |
| A new schema step in `backend/lib/database.dart` | Back up first (section 3), then restart the backend. The upgrade runs on start. |
| `pubspec.yaml` (either one) | `make bootstrap` (runs `flutter pub get` and `dart pub get` in `backend/`), then restart what changed. |
| `dev/Caddyfile` (for example the 64 KB body limit) | `sudo cp dev/Caddyfile /etc/caddy/Caddyfile && sudo systemctl reload caddy` |
| `web/manifest.json` (splash and browser-bar colours) | Nothing shows locally. `flutter run` doesn't serve it ("manifest not generated in run mode"); it only applies to a real build (`flutter build web`). |
| Your wifi network | `sudo systemctl restart 'food-orders-mdns@*'`, so phones find `customer.local` at the new address. |
| `dev/mdns-publish.sh` | The service runs a root-owned copy, not the repo file, so copy it again: `sudo install -m 755 -o root -g root dev/mdns-publish.sh /usr/local/lib/food-orders/mdns-publish.sh && sudo systemctl restart 'food-orders-mdns@*'` |
| `dev/food-orders-mdns@.service` | `sudo cp dev/food-orders-mdns@.service /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl restart 'food-orders-mdns@*'` |

About `r` and `R` in the `flutter run` terminal: Flutter 3.47 lists **`r` = hot reload**, **`R` = hot restart** and **`q` = quit**, also with `-d web-server`.
- The same terminal warns: "The web-server device requires the Dart Debug Chrome extension for debugging".
- **Unverified:** whether `r`/`R` reach an ordinary browser tab without that extension.
- The safe routine is **`R` plus a hard refresh**; if nothing changes, **`q` and start again**.
- Pulling someone else's changes: do whichever rows above apply (Flutter only, backend only, proxy only, or `make bootstrap`).

---

## 3. Database

**Where it lives:**
- The database is `backend/data/orders.db`. Set `ORDERS_DB=/path/to/file.db` before starting the backend to use another file.
- Menu pictures are in `backend/data/images/`. `IMAGES_DIR=/path` overrides it.
- Both are git-ignored (they hold customer names and your photos); never commit them.

**Schema version:** the database upgrades itself step by step on start. It's at **version 15** now:
- 1: orders;
- 2: menu;
- 3: categories and toppings;
- 4: Ăn vặt;
- 5: pictures;
- 6: sold-out;
- 7: how an order is paid (`payment_method`, `payment_due_at`; old orders read as cash);
- 8: old `pending` and `accepted` orders become `preparing`;
- 9: old `delivered` orders become `finished`, old `ready` orders become `preparing`;
- 10: `payment_method` also accepts `bank_transfer_static` (the no-amount QR);
- 11: the `staff_sessions` table (staff login; token hashes only);
- 12: the `order_status_log` table (who changed which order's status; see **Ai đã đổi trạng thái đơn?** below);
- 13: the customer order key (`customer_key_hash`);
- 14: when the payment was finished (`payment_finished_at`);
- 15: the translated menu names (`menu_name_translations`, see 3c).

Steps 8 through 15 **can't be undone**, so back up first. Restart the backend before you reload the apps, so every upgrade has run.

Check it with `sqlite3 backend/data/orders.db "PRAGMA user_version"`. A failed step rolls back completely and leaves the old version.

**Backup.** Always back up before starting a backend that has a new schema step, and before big hand edits.

```bash
# backend stopped:
cp backend/data/orders.db "backend/data/orders.$(date +%F-%H%M).db"
# or while it runs (needs the sqlite3 CLI):
sqlite3 backend/data/orders.db ".backup backend/data/orders.$(date +%F-%H%M).db"
```

- Back up the pictures with the database: `cp -r backend/data/images "backend/data/images.$(date +%F-%H%M)"`.
- Copies next to the original don't survive a disk failure; copy one elsewhere now and then.

**Restore** (unverified on your real database until you try it once):
1. Stop the backend (Ctrl+C).
2. Keep the current file just in case: `cp backend/data/orders.db backend/data/orders.before-restore.db`
3. Copy the backup you want back: `cp backend/data/orders.2026-11-17-0414.db backend/data/orders.db` (use your file's name).
4. If you also backed up pictures, copy that folder back over `backend/data/images/`.
5. Start the backend. If the backup is from an older schema version, it upgrades again on start.

**Editing the menu and pictures:**
- Use the `sqlite3` CLI (install once: `sudo apt install sqlite3`). The examples (change a price, add an item, Ăn vặt, toppings, pictures, sold out) are in `CLAUDE.md` → "Editing the menu".
- Staff can also change a price or sold-out over HTTP with the staff ID and password (section 4), and **add** an item from the restaurant app (section 3a).
- To add a picture:
  1. copy the file into `backend/data/images/`. Name rules: lowercase letters, digits and `-`, starting with a letter or digit, up to 64 characters before the extension, then `.jpg`, `.jpeg`, `.png` or `.webp`. The file is at most 1 MiB (the full rule is in `CLAUDE.md` → "Editing the menu");
  2. set it with `sqlite3`;
  3. check it at `http://customer.local/api/images/<name>`.

**When the order store is full:**
- The backend keeps at most **10,000 orders**. After that, new orders get "Order storage is full" (503); old orders are never deleted automatically.
- To make room: stop the backend, back up, then delete old finished orders. In this example, **change the date**: it removes finished ("Đã phục vụ") and cancelled orders placed before it.

  ```bash
  sqlite3 backend/data/orders.db "DELETE FROM orders WHERE status IN ('finished', 'cancelled') AND placed_at < '2026-01-01'"
  ```

- The restaurant screen shows only the newest 500 orders.

**Mock orders for testing the Excel reports** (dev only; adds `finished` and `cancelled` orders with ids starting `mock-`, built from your current menu):
1. Stop the backend and make a dated backup (see **Backup** above).
2. Run it from the project root. It prints the database path and asks you to type `yes`:

   ```bash
   dart run backend/bin/seed_mock_orders.dart                      # last full month, added to what is there
   dart run backend/bin/seed_mock_orders.dart --month=2026-10      # a month you choose
   dart run backend/bin/seed_mock_orders.dart --month=2026-10 --clean   # first delete earlier mock- orders
   ```

   `--db=PATH` picks another file (default: `ORDERS_DB`, else `backend/data/orders.db`); `--yes` skips the question. Running it twice without `--clean` doubles that month's mock data.
3. It refuses to run if the total would reach the 10,000-order limit.
4. Remove all mock orders again (backend stopped):

   ```bash
   sqlite3 backend/data/orders.db "DELETE FROM orders WHERE id LIKE 'mock-%'"
   ```

**Never delete `orders.db` to "re-seed".** That wipes every order and resets the menu to the starting list.

**Ai đã đổi trạng thái đơn? (who changed an order's status, schema step 12):**
- Every real status change is recorded in table `order_status_log`: the order id, the status it came from and went to, which route did it (`via`: `create`, `patch`, `confirm-payment`, `staff-switch-to-cash`, `switch-to-cash`, `renew-payment` or `expiry-sweep`), the actor kind (`staff-session`, `staff-password`, `customer` or `system`), the staff session id and its device label when a session did it, and when. A no-op (setting the status it already has), and a request the server refused (401, 403, 409, 404), write nothing.
- One order's history, oldest first:

  ```bash
  sqlite3 backend/data/orders.db "SELECT at, from_status, to_status, via, actor_kind, device_label FROM order_status_log WHERE order_id = 'ORDER_ID' ORDER BY id"
  ```

- The last 50 changes across every order:

  ```bash
  sqlite3 backend/data/orders.db "SELECT at, order_id, from_status, to_status, via, actor_kind, device_label FROM order_status_log ORDER BY id DESC LIMIT 50"
  ```

- **Privacy:** never a customer name, an item, an amount, a token or a password — only the facts above. There's one shared staff login, so this says which session (which tablet) made the change, not which person.
- **Keeps at most 50,000 rows** (a ring buffer: once full, the oldest rows are dropped to make room; a status change is never refused because of it).
- **Orders changed before this feature (schema step 12) have no record.**
- **No screen or route reads this in the app yet** — the `sqlite3` CLI above is the only way, for now.

---

## 3a. Add a menu item from the restaurant app

Staff can add a dish or drink without `sqlite3`. It needs the staff login (section 4d); if the backend was started without a staff ID and password (section 4) it answers 403 and the app says "Chức năng sửa thực đơn đang tắt trên máy chủ".

1. **If the item has a picture,** first copy the file into `backend/data/images/` (see "To add a picture" in section 3). Name rule: lowercase letters, digits and `-`, then `.webp`, `.jpg`, `.jpeg` or `.png`; for example `xoi-ga.webp`. Skip this for an item without a picture.
2. Open `http://restaurant.local`, press the menu-edit button in the top bar ("Chỉnh sửa thực đơn"), then the add button at the top right ("Thêm món"). The add button appears once the menu has loaded.
3. Be signed in (section 4d). The app sends the request with your staff session; it doesn't ask for the password again.
4. Fill in the form ("Thêm món mới"):
   - **Tên món** (name): required, up to 100 characters;
   - **Mô tả** (description): optional, up to 500 characters;
   - the price in VND, a whole number from 0 to 1,000,000;
   - **Mục** (category): Đồ ăn, Ăn nhẹ, Đồ uống or Ăn vặt. You must choose one;
   - **Cho phép thêm topping**: shown only for Đồ ăn;
   - **Tên tệp ảnh** (picture file name): optional. Type the same name as the file from step 1. The app does **not** check that the file exists: an unknown name just shows the placeholder, so open `http://customer.local/api/images/<name>` to check it.
5. Press "Thêm". A message "Đã thêm: …" appears and the item is available at once. Open `http://customer.local` (reload if it was open) and look under its category.

**The item's id.** The server makes it from the name: lower case, accents removed, `đ` becomes `d`, other characters become `-`, at most 48 characters. "Xôi gà" becomes `xoi-ga`. If that id is taken, it becomes `xoi-ga-2`, then `xoi-ga-3`. The id **never changes** afterwards, even if the name is edited with `sqlite3`; keep it stable (see "Keep ids stable" in `CLAUDE.md` → "Editing the menu").

**If it fails** (except an ended session, below, the form reopens with what you typed and an error at the top):
- **"Đã có món trùng tên trong mục này":** an item with the same name is already in that category (capitals and accents don't matter). Use another name or category.
- **"Thực đơn đã đầy, không thêm được món nữa":** the menu holds 300 items, the maximum. Remove an item with `sqlite3` first.
- **Session ended (401):** the session expired or was ended (for example by a backend restart): the app shows the login screen. Sign in again and add the item again; the earlier tap is not repeated.
- **Editing disabled (403):** the backend was started without a valid `STAFF_ID` and `STAFF_PASSWORD` (section 4).
- **Name, description or picture-name errors:** the message under the field says the limit.

**What the app can't do yet:** rename an item, delete it, or change the description, category or picture of an existing item. These still need `sqlite3`: the commands are in `CLAUDE.md` → "Editing the menu". The app changes only the price and sold-out switch of existing items.

**Before bigger menu edits,** make a dated backup of `orders.db` (and the images folder), as in section 3. A single add is easy to undo with `sqlite3` (`DELETE FROM menu_items WHERE id = '...'`), but a backup is cheap.

**Unverified (owner acceptance):** that these steps work end to end in your browser against the real backend; agents have not clicked through them.

---

## 3b. Trạng thái "Đã phục vụ" và đổi trạng thái

The restaurant app moves orders through these statuses: "Chờ thanh toán" (`awaiting_payment`), "Đang chuẩn bị" (`preparing`), "Đã thanh toán" (`paid`), "Đã phục vụ" (`finished`) and "Đã hủy" (`cancelled`). The old "ready" and "delivered" are gone. Full rules: `CLAUDE.md` → "Order rules".

**The usual flow, per payment type:**
- **Cash:** the order arrives "Đang chuẩn bị". When it is served, tap "Đánh dấu đã phục vụ".
- **Chuyển khoản (the QR image, section 4e):** the order arrives "Chờ thanh toán". When the money is in your bank app, tap "Đã nhận chuyển khoản": it becomes "Đã thanh toán" (in the kitchen queue). When it is served, tap "Đánh dấu đã phục vụ".
- **Old transfer with an amount in the QR** (suspended for new orders, section 4a): "Đã nhận chuyển khoản" makes it "Đang chuẩn bị".
- **Old orders:** when the new backend first started, every old `delivered` order became "Đã phục vụ" and every old `ready` order became "Đang chuẩn bị" (schema step 9). An old `ready` order (now "Đang chuẩn bị") may already have been served: check it and tap "Đánh dấu đã phục vụ" once.

**Changing a status needs a staff login.** Every status button sends the request as the signed-in staff session (section 4d). Signed out, the restaurant app shows the login screen first.

**The buttons on a card:**
- **"Đổi trạng thái"** lists every status the order may move to. A cancelled order has no picker.
- **Asks first:** a move to "Đã thanh toán" or "Đã phục vụ" (also through the main button, also for a cash order, and "Đã nhận chuyển khoản" on a QR-image order) first asks "Vui lòng kiểm tra nếu đơn hàng đã được thanh toán". A move to "Đã phục vụ" also says it changes the month's report.
- **"Hủy đơn"** (and "Đã hủy" in the picker) asks "Hủy đơn này?" and says that a cancelled order can't be changed back.
- **Every other move is sent at once, without asking.**
- **A cash order can be moved to "Chờ thanh toán"** (for example, a customer who will pay later). It stays a cash order: only staff, and the customer's own banner, see it as waiting; no payment page opens for the customer, and it never expires. A cash order can **not** be moved to "Đã thanh toán"; for cash, "Đang chuẩn bị" or "Đã phục vụ" already means paid.

**"Đã hủy" is final.** The app can never move a cancelled order back, whoever cancelled it. If staff cancel by mistake, handle that order by hand. The one exception is a transfer order cancelled **by the payment deadline** (the old 5-minute QR): the customer can still renew it or switch it to cash within 15 minutes, and staff can switch it to cash at any time ("Chuyển sang tiền mặt").

**"Đã phục vụ" changes the books.** Both Excel reports count only "Đã phục vụ" orders, and every download is computed again. Moving an order **into or out of** "Đã phục vụ" changes the report of the month in its order date, **also for a month you already downloaded**: download that month again (section 4b).

**Who changed a status** is recorded since schema step 12 (see **Ai đã đổi trạng thái đơn?** in section 3): which login session and device label, not which person (there is one shared staff login). Changes made before step 12 have no record.

**Upgrading to this version** (the order matters):
1. Stop the backend (Ctrl+C).
2. Make a dated backup (section 3). Steps 9 to 13 run on the first start and can't be undone (step 13 is the customer order key, section 4f).
3. Start the new backend (section 1) and wait for its startup lines.
4. **Then** reload both apps (hard refresh). A tab left open from before doesn't know "Đã phục vụ" and hides those orders; its status changes get 400 or 401 until it is reloaded and signed in.

**Unverified (owner acceptance):** these steps on your machine and in your browser; agents have not clicked through them.

---

## 3c. Translate a menu name

In another language than Vietnamese, the customer app shows a translation under each dish, drink and topping name. The translations are in the table `menu_name_translations`, by the **exact Vietnamese name**. Make a backup first (section 3). Changes show on the next menu load, with no restart.

```bash
# see the translations of one item
sqlite3 backend/data/orders.db "SELECT locale, text FROM menu_name_translations WHERE name_vi = (SELECT name FROM menu_items WHERE id = 'tra-da')"
# add or correct one (the name comes from the item, so it can't be mistyped)
sqlite3 backend/data/orders.db "INSERT OR REPLACE INTO menu_name_translations (name_vi, locale, text) SELECT name, 'en', 'Chicken sticky rice' FROM menu_items WHERE id = 'xoi-ga'"
# the same for a topping
sqlite3 backend/data/orders.db "INSERT OR REPLACE INTO menu_name_translations (name_vi, locale, text) SELECT name, 'en', 'Extra pate' FROM toppings WHERE id = 'pate'"
# what is missing: names with fewer than the 9 languages
sqlite3 backend/data/orders.db "SELECT m.name, count(t.locale) FROM (SELECT name FROM menu_items UNION SELECT name FROM toppings) m LEFT JOIN menu_name_translations t ON t.name_vi = m.name AND t.locale IN ('en','de','es','fr','ru','lo','ja','zh','ko') GROUP BY m.name HAVING count(t.locale) < 9"
# remove one
sqlite3 backend/data/orders.db "DELETE FROM menu_name_translations WHERE name_vi = (SELECT name FROM menu_items WHERE id = 'tra-da') AND locale = 'en'"
```

- **Replace the ids with your own** (`xoi-ga` and `pate` are examples; list them with `SELECT id, name FROM menu_items` or `toppings`). An id that doesn't exist adds nothing and gives no error.
- **Language codes:** `en`, `de`, `es`, `fr`, `ru`, `lo`, `ja`, `zh`, `ko`. A wrong code such as `jp` is stored but never shown; the "missing" command then still lists the name.
- **At most 100 characters,** on one line. A longer one is refused or skipped.
- **Renaming an item drops its translations:** it shows in Vietnamese until you add them again under the new name. So does a new item.
- **An apostrophe** in a text is typed twice: `'Riz gluant à l''omelette'`.
- Orders, the restaurant app and the reports always use the Vietnamese name.
- On a server, use the path and user from `docs/deploy.md` (11a.9 for Docker).

---

## 4. Staff ID and password

Staff-only routes need one shared staff ID and password, set when the backend starts. Today they are the month export (the restaurant app's download button, "Xuất đơn hàng theo tháng", `GET /api/orders/export`), changing a price or sold-out (`PATCH /api/menu/<id>`), adding a menu item (`POST /api/menu`, section 3a), changing an order's status (`PATCH /api/orders/<id>`, section 3b), and the two staff payment buttons in the restaurant app ("Đã nhận chuyển khoản" and "Chuyển sang tiền mặt"). In the restaurant app, staff sign in once with this pair and then work with a session (section 4d); only the export asks for the password every time.

**What changed for you:** the old `STAFF_TOKEN` is no longer used. Start the backend with `STAFF_ID` and `STAFF_PASSWORD`, otherwise the staff login, status changes, the export, menu edits and the staff payment buttons stay off (403).

- **Choose them once and keep them safe** (password manager).
  - The ID is 1–64 characters, e.g. `staff`.
  - The password is at least 12 characters. A random one: `openssl rand -hex 12`.
  - Plain letters, digits and symbols only, with no Vietnamese accents: browsers refuse other characters in request headers.
  - Spaces at the start or end are ignored, so don't rely on them.
- **Start with them:**
  ```bash
  cd backend
  read -r STAFF_ID && read -rs STAFF_PASSWORD && export STAFF_ID STAFF_PASSWORD && dart run bin/server.dart
  ```
  Type the ID and press Enter, then the password and press Enter. The ID is shown as you type; the password isn't, and neither value lands in your shell history.
  - Typing `export STAFF_PASSWORD=...` on the command line *would* save it in history, so don't.
  - The values exist only in that terminal; a second terminal doesn't have them.
- **What the answers mean:**
  - **401:** the ID or password is missing or wrong, or the staff session has ended (section 4d). The server never says which half was wrong.
  - **403:** staff routes are off: the backend was started without valid values.
  - **429:** locked; see the next point.
- **The one-minute lock:**
  - After **5 wrong tries within 60 seconds** (a wrong login, or wrong password headers), every request that uses the password (the login, the export, curl with the password headers), even a correct one, is refused for 60 seconds. Staff already signed in keep working: a request with a valid session is never locked out.
  - The lock is for everyone, not per person: behind the proxy every request looks the same.
  - It stops someone on the wifi from guessing the password. The catch is that they can lock out the login, the export and password-header requests for a minute at a time (signed-in devices keep working).
- **Changing them:**
  1. Stop the backend (Ctrl+C).
  2. Start it again with new values, using the `read` line above.
  3. Check them (below), then tell staff the new pair.

  There's nowhere else they're stored, so there's nothing to clean up in the database. The old pair stops working at once, and the restart signs every device out (section 4d): staff sign in again with the new pair.
- **Never** write them into a file inside the project, and never commit them.
- **They cross your wifi in plain text.** `http://restaurant.local` has no HTTPS, so anyone on the same network who captures traffic could read them, and with them download customer names. Use them only on a wifi you trust until HTTPS is set up (for hosting, see the deploy cards).
- **Example edit** (this marks Trà đá sold out):

  ```bash
  curl -X PATCH -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" \
    -H 'Content-Type: application/json' \
    -d '{"available": false}' http://customer.local/api/menu/tra-da
  ```

  This only works in a terminal where you've already set both (the same `read … && export STAFF_ID STAFF_PASSWORD` step). On a shared machine, put the headers in a file and use `curl -H @file`, so other users can't see them with `ps`.

### How to check your staff ID and password

None of these steps prints the password, not even its length.

**1. In the terminal that will start the backend** (before `dart run`):

```bash
[ -n "$STAFF_ID" ] && echo "STAFF_ID is set" || echo "STAFF_ID is NOT set"
[ -n "$STAFF_PASSWORD" ] && echo "STAFF_PASSWORD is set" || echo "STAFF_PASSWORD is NOT set"
[ "${#STAFF_ID}" -ge 1 ] && [ "${#STAFF_ID}" -le 64 ] && echo "ID length OK" || echo "ID must be 1-64 characters"
[ "${#STAFF_PASSWORD}" -ge 12 ] && echo "password long enough" || echo "password too short (needs 12+)"
printf %s "$STAFF_ID" | LC_ALL=C grep -q '[^ -~]' && echo "ID has accents or special characters: not allowed" || echo "ID characters OK"
printf %s "$STAFF_PASSWORD" | LC_ALL=C grep -q '[^ -~]' && echo "password has accents or special characters: not allowed" || echo "password characters OK"
```

(The lengths count spaces at the ends too, but the backend ignores those, so a value of only spaces counts as unset.)

**2. After starting the backend, read its startup line:**

- Good: `staff routes: enabled (STAFF_ID and STAFF_PASSWORD set)`.
- Bad: `staff routes: disabled (STAFF_ID / STAFF_PASSWORD unset or invalid: ID 1-64 characters, password at least 12, printable ASCII)`. Stop the backend and go back to step 1.
- If you also see `note: STAFF_TOKEN is no longer used; set STAFF_ID and STAFF_PASSWORD`:
  1. stop the backend and run `unset STAFF_TOKEN`;
  2. remove it from any shell profile where you set it;
  3. start again.

"Enabled" only means both values are usable, not that staff will type the right ones. Step 3 proves that.

**3. Prove the pair works** with one request from the same terminal (in another terminal, set them again first with the `read … && export STAFF_ID STAFF_PASSWORD` part of the start line, without `dart run`). Put a real month instead of `2026-11`:

```bash
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" \
  "http://customer.local/api/orders/export?month=2026-11"
```

`-o /dev/null` throws the downloaded file away and `-w` prints only the status code. `restaurant.local` works too. Without the proxy, use `http://localhost:3000/orders/export?month=2026-11` (no `/api`). While curl runs, other users on the machine can see the headers with `ps`; that's fine on your own laptop.

| Code | Meaning |
|---|---|
| **200** | The pair is right. |
| **401** | Wrong ID or password. |
| **403** | Staff routes are off: see step 2. |
| **429** | Locked after too many wrong tries. Wait up to 60 seconds (`curl -i` shows the exact number in `Retry-After`); a correct pair is refused too until then. |
| **400** | The pair was accepted, but the month isn't `YYYY-MM`. |
| **000** or **502** | Nothing answered: the backend (or the proxy) isn't running. Start it (section 1). |

**Test the right pair once.** Don't test wrong passwords over and over: 5 wrong tries lock the login and the export for everyone for a minute.

**4. Does the backend that's already running have them?**
- Look for the `staff routes:` line in that backend's terminal, or run step 3 against it: 200 means yes.
- `ps` doesn't show environment variables. Don't look in `/proc/<pid>/environ`: it prints the password in clear text. Never paste its output anywhere.
- If unsure, stop the backend and start it again from a terminal where steps 1–3 pass.

**5. In the restaurant app:** sign in (section 4d), or open the download button ("Xuất đơn hàng theo tháng") and type the ID and password.
- **"Sai mã nhân viên hoặc mật khẩu":** 401, a wrong pair. The password field is cleared.
- **"Thử sai quá nhiều lần. Thử lại sau N giây."** (or "…Vui lòng thử lại sau."): 429, locked.
- **"Chức năng xuất dữ liệu đang tắt trên máy chủ"** (export) or **"Máy chủ chưa bật đăng nhập nhân viên"** (login screen, section 4d): 403, the backend was started without valid values.
- **"Chỉ dùng chữ không dấu, số và ký hiệu thông thường":** the typed value has characters a browser can't send.

The app never stores the pair: the login keeps only a session (section 4d), and the export asks for the password every time. The browser's password manager doesn't save it, on purpose: the tablet may be shared.

The variables themselves are listed in section 9.

---

## 4a. Shop and bank settings

Ten settings tell the backend your shop details (for the summary report), your payment QR picture (for "Chuyển khoản", section 4e) and your bank account (for the old QR-with-amount transfer, now suspended for new orders). They are read **once, when the backend starts**, so after any change you restart it. Details and rules: `CLAUDE.md` → "Shop and bank settings".

| Variable | What it is | Rule |
|---|---|---|
| `SHOP_NAME` | first line of the summary report, written exactly as you type it | up to 200 characters |
| `SHOP_TAX_CODE` | tax code | digits and `-`, up to 20 characters |
| `SHOP_ADDRESS` | address | up to 200 characters |
| `SHOP_LOCATION` | business location | up to 200 characters |
| `SHOP_REPRESENTATIVE` | name under the signature line | up to 100 characters |
| `BANK_BIN` | your bank's 6-digit id | exactly 6 digits |
| `BANK_ACCOUNT` | account number | digits only, up to 19 |
| `BANK_ACCOUNT_NAME` | account holder name shown to the customer | up to 100 characters |
| `BANK_NAME` | bank name shown to the customer | up to 100 characters |
| `STATIC_QR_IMAGE` | the file name of your payment QR picture in `backend/data/images/` (section 4e) | a picture name: lowercase letters, digits and `-`, starting with a letter or digit, at most 64 characters before the extension, ending `.png`, `.jpg`, `.jpeg` or `.webp` |

- **What switches on:** all five `SHOP_*` = the summary report; `STATIC_QR_IMAGE` with its file in the images folder = "Chuyển khoản" in the cart (section 4e); all four `BANK_*` = the account details for orders already stored with the old QR-with-amount transfer. If one value is missing or wrong, only that feature stays off and the backend still starts.
- **Where to put them:** nowhere in the project. Type them at the start command (below) so they stay out of your shell history and out of every file. **Never commit them.** (On a hosted server they go in the service's environment file instead: see `docs/deploy.md`.)
- **Start with them** (stop the backend first if it runs, Ctrl+C):

  ```bash
  cd backend
  read -r STAFF_ID && read -rs STAFF_PASSWORD && export STAFF_ID STAFF_PASSWORD
  for v in SHOP_NAME SHOP_TAX_CODE SHOP_ADDRESS SHOP_LOCATION SHOP_REPRESENTATIVE \
           BANK_BIN BANK_ACCOUNT BANK_ACCOUNT_NAME BANK_NAME STATIC_QR_IMAGE; do
    read -r -p "$v: " "$v" && export "$v"
  done
  dart run bin/server.dart
  ```

  It asks for the staff ID and password first, then each setting by name; type the value and press Enter. Accents are fine in the shop and bank texts. A value with only spaces or empty counts as not set.
- **Check:** read the three startup lines. Good: `shop details for reports: enabled` and `static QR transfer: enabled`. `bank transfer: disabled` is fine unless orders made with the old QR-with-amount transfer are still open (it is suspended for new orders, below). Otherwise `disabled (missing or invalid: ...)` lists the variable **names** to fix; values are never printed. Stop the backend, start it again and re-type.
- **The old transfer (QR with the amount, 5-minute countdown) is suspended for new orders** (your decision, 2026-11-26): the cart no longer offers it and the backend refuses a new one (503 "Bank transfer is suspended"). Orders already stored that way keep working, and the notes below are for them. To switch it back on, change **both** switches and restart the backend and the customer app: `bankTransferSuspendedForNewOrders` in `backend/lib/orders_api.dart` (to `false`) and `offerAmountQrTransfer` in `lib/customer/pages/cart_page.dart` (to `true`; give that tile its own label first, both are called "Chuyển khoản"). That is a code change: ask for it as a task.
- **Unverified (owner acceptance):** scanning the old QR with a real banking app and seeing the right account and amount. Agents can't scan.
- **How the old transfer works for staff:**
  - Look in your bank app for the transfer content shown on the card; when the money is there, tap "Đã nhận chuyển khoản".
  - After 5 minutes without payment the order is cancelled by the server. The customer can switch to cash or get a new QR within 15 minutes of that; you can switch an expired order to cash at any time ("Chuyển sang tiền mặt").
  - A transfer that arrives late (or twice) is sorted out by hand in your bank app; the app never moves money and can't confirm a cancelled order.

---

## 4b. Download the monthly reports

In the restaurant app, press the download button in the top bar ("Xuất đơn hàng theo tháng"), choose the month and the report, type the staff ID and password, then "Tải xuống".

| Choice | File | Needs |
|---|---|---|
| "Báo cáo tổng hợp theo ngày (Excel)" (preselected) | `bao-cao-tong-hop-YYYY-MM.xlsx` (sheets `gộp` and `tách`) | the five `SHOP_*` settings (section 4a); otherwise "Chưa cài đặt thông tin quán trên máy chủ" |
| "Chi tiết từng đơn trong tháng (Excel)" | `chi-tiet-YYYY-MM.xlsx` | nothing extra |
| "Danh sách dòng món (CSV)" | `orders-YYYY-MM.csv` | nothing extra |

- Both Excel reports count only **`finished`** orders ("Đã phục vụ"), and put each order on the day written in its `placedAt` (the customer's phone clock). They show no customer names. The summary lists every day of the month (0 on days without orders); the detail report skips days without orders.
- **Moving an order into or out of "Đã phục vụ" changes the report of its month**, also for a month you already downloaded: nothing is stored, so download that month again (section 3b).
- The CSV lists every order line with all statuses and customer names. Keep it private.
- **From a terminal** instead (put a real month; the staff ID and password must be set in that terminal, see section 4):

  ```bash
  curl -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" -o bao-cao-tong-hop-2026-11.xlsx "http://customer.local/api/orders/export?month=2026-11&report=summary"
  curl -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" -o chi-tiet-2026-11.xlsx "http://customer.local/api/orders/export?month=2026-11&report=detail"
  curl -H "X-Staff-Id: $STAFF_ID" -H "X-Staff-Password: $STAFF_PASSWORD" -o orders-2026-11.csv "http://customer.local/api/orders/export?month=2026-11"
  ```

- **No data to try it on?** Add fake orders with the mock tool (section 3), then delete them again.
- Old USD test orders (prices like `9.5`) don't add up in Vietnamese Excel; delete them first (after a backup).
- **Unverified (owner acceptance):** that Excel shows the reports like your sample files. Agents can't open Excel.

---

## 4c. Languages

Both apps speak 10 languages: Tiếng Việt (the default), English, Deutsch, Español, Français, Русский, ລາວ, 日本語, 中文, 한국어. Background and rules: "Languages" in `CLAUDE.md`.

### The first visit

The customer site asks for the language when that browser has none saved: tap one, or close the question to keep Vietnamese. It asks again in a private window, on another phone or after the site's data is cleared. The restaurant site doesn't ask.

### Change the language of an app

1. Open the app (customer menu or restaurant orders screen) and tap the **globe icon** in the top bar.
2. Pick a language. The whole app switches at once; the current one has a check mark.
3. The choice is remembered **in that browser, for that site**. The customer site and the restaurant site remember separately, and a different browser or phone starts again in Vietnamese. It survives a reload.

To forget the choice (back to Vietnamese, and the customer site asks again): in Chrome open DevTools (F12), then Application, Local storage, pick the site, delete the key `food_orders_locale`, and reload. Clearing the site's data in the browser settings does the same.

Not translated, on purpose: the monthly CSV and Excel reports, server error messages, menu item descriptions, and menu names in the restaurant app. In the customer app, dishes, drinks and toppings keep their Vietnamese name, with the translation in small print below; section 3c shows how to correct one. Prices always show as `25.000 VNĐ`. The browser tab title follows the language; the installed-app name (`web/manifest.json`) stays "Đặt Món".

### Add an 11th language

Example: Thai, code `th`. Every step is needed; the tests catch a missing one.

1. Copy `lib/shared/l10n/app_vi.arb` to `lib/shared/l10n/app_th.arb`. Set `"@@locale": "th"` and translate **every** key (a key missing in one language fails the test). Keep placeholders such as `{name}` unchanged. Plural messages need the forms of that language.
2. In `lib/shared/locale_controller.dart`, add `Locale('th')` to `LocaleController.supported`. The list order is the picker order.
3. In `lib/shared/widgets/language_picker.dart`, add the language's own name to the `languageNativeNames` map (e.g. `'th': 'ไทย'`). Without it the picker and the first-visit question show the bare code.
4. Update the tests that pin the list: `test/shared/arb_completeness_test.dart` and `test/shared/locale_controller_test.dart` (count 10 to 11, new code in the set), the names map in `test/shared/language_picker_test.dart`, and the `hasLength(10)` check on `AppLocalizations.supportedLocales` in `test/restaurant_l10n_test.dart`. Any other test that fails after step 2 pins the list too; `make test` shows which.
5. Check that Flutter's own widgets have the language (`flutter_localizations` covers most, Lao was checked for Material text only, in `test/shared/app_localizations_smoke_test.dart`); a language it doesn't cover needs extra work, so ask first.
6. Run `flutter pub get` (or `flutter gen-l10n`) to regenerate `lib/shared/l10n/app_localizations*.dart`, then `make test`, then `make check`. Commit the new generated files with the ARB file.
7. Add the language to the review log below, marked "not reviewed", and update the wording note in `lib/shared/l10n/README.md`.

### Review or update one language's wording

1. Give the language's file (`lib/shared/l10n/app_xx.arb`) to a fluent speaker. Each line is `"key": "text"`; they correct only the text, never the key or `{placeholders}`.
2. Apply the corrections in the ARB file, run `flutter gen-l10n`, `make test`, and check the screens in the app (long words can overflow buttons).
3. Record the sign-off in the table below: date, who reviewed, what was covered. Then update the wording note in `CLAUDE.md` ("Languages") and `lib/shared/l10n/README.md`.

### Language review log

State as of 2026-11-23. "Not reviewed" means the text is a machine-translated draft that no fluent speaker has checked; it ships that way with the owner's explicit acceptance.

| Language | Code | Status | Date | Reviewer |
|---|---|---|---|---|
| Tiếng Việt | `vi` | owner-accepted (the text accepted earlier; strings added since, in the menu editor, export dialog and payment buttons, are drafts awaiting acceptance) | 2026-11-23 | owner |
| English | `en` | not reviewed (partly restored from the old English, partly redrafted) | | |
| 中文 | `zh` | not reviewed (machine-translated) | | |
| ລາວ | `lo` | not reviewed (machine-translated) | | |
| Español | `es` | not reviewed (machine-translated) | | |
| Français | `fr` | not reviewed (machine-translated) | | |
| Русский | `ru` | not reviewed (machine-translated; plural forms need care) | | |
| Deutsch | `de` | not reviewed (machine-translated) | | |
| 한국어 | `ko` | not reviewed (machine-translated) | | |
| 日本語 | `ja` | not reviewed (machine-translated) | | |

**Strings added after 2026-11-23** (keys listed in `lib/shared/l10n/README.md`), none reviewed yet:

| Group | Keys | `vi` | other 9 languages |
|---|---|---|---|
| Status "Đã phục vụ" and status changes (section 3b) | `statusFinished`, `orderMarkFinished`, `orderCheckPaidNote`, `orderCancel*`, `orderChangeStatus*`; removed: `statusReady`, `statusDelivered`, `orderMarkReady`, `orderMarkDelivered` | "Đã phục vụ", "Đánh dấu đã phục vụ" and "Vui lòng kiểm tra nếu đơn hàng đã được thanh toán" are your words; the other 8 are drafts awaiting your acceptance | machine drafts, unverified (`en` drafted) |
| Staff login (section 4d) | `staffLoginButton`, `staffLoginBusy`, `staffDeviceLabel*`, `staffLoginDisabled`, `staffLoginFailed`, `staffLogout`, `staffSessionEnded`, `exportPasswordNote` | drafts awaiting your acceptance | machine drafts, unverified (`en` drafted) |
| Payment QR picture (section 4e) | `paymentBankTransferStatic`, `statusPaid`, `paymentStatic*` | `paymentStaticMessage` is your sentence; "Chuyển khoản" copies the existing label; "Đã thanh toán", "Tải mã QR", the helper line and the transfer-note texts are drafts awaiting your acceptance | machine drafts, unverified (`en` drafted) |
| Menu change, too many orders, busy transfer, lost order (customer cart and payment pages) | `customerOrderMenuChanged`, `customerOrderTooMany`, `customerTransferBusy`, `customerOrderNotFoundHere` | drafts accepted as defaults on 2026-12-04 (PS-19), to be checked when you see them in the app | machine drafts, unverified (`en` drafted) |
| What changed after a refused order (customer cart, 409; owner decision PAYUI14, 2026-12-06) | `customerOrderMenuChangedDetail`, `customerChangeSoldOut`, `customerChangePrice`, `customerChangeToppingGone` | drafts awaiting your acceptance (e.g. "Xôi thịt đã hết", "giá Xôi thịt đổi từ 25.000 VNĐ → 27.000 VNĐ", "Thêm chả không còn") | machine drafts, unverified (`en` drafted; formal register in `de` and `es`) |
| Checkout: payment picker and order confirmation (customer cart; owner decisions PAYUI1, PAYUI2, PAYUI9, PAYUI10, 2026-12-07) | `customerPayMethodTitle`, `customerPayTransferVietQr`, `customerChooseMethodFirst`, `customerCheckoutButton`, `customerConfirmTitle`, `customerConfirmPay`, `customerConfirmBack`, `customerConfirmName`, `customerConfirmLine` | drafts awaiting your acceptance (the wording is yours from the request: "Thanh toán", "Xác nhận đơn hàng", "Quay lại để chỉnh sửa đơn") | machine drafts, unverified (`en` drafted; formal register in `de` and `es`) |
| Price or item changed before paying (customer confirmation screen and cart; owner decision PAYUI14, 2026-12-06) | `customerConfirmChangedTitle`, `customerConfirmChangedTotal`, `customerOrderTotalDiffers`; removed: `customerPlaceOrder` (PAYUI15) | drafts awaiting your acceptance (e.g. "Giá hoặc món trong đơn vừa thay đổi so với lúc bạn chọn:", "Tổng mới: 76.000 VNĐ. Vui lòng xem lại rồi xác nhận lại.") | machine drafts, unverified (`en` drafted; formal register in `de` and `es`; typographic apostrophe rule not needed in `fr`) |
| Enlarged QR view and saving the QR to the phone (owner decisions QRV1 to QRV3, 2026-12-07) | `paymentStaticQrTapToEnlarge`, `paymentStaticQrZoomHint`, `commonClose`, `paymentStaticSaveShareHint`, `paymentStaticSavedToDownloads` | drafts awaiting your acceptance (the card's defaults; "Tải mã QR" is unchanged) | machine drafts, unverified (`en` drafted; formal register in `de` and `es`) |

---

## 4d. Đăng nhập nhân viên (staff login)

The restaurant app opens on a login screen ("Đăng nhập nhân viên"). Staff sign in once; every staff button then works without typing the password again. Rules: `CLAUDE.md` → "Staff session".

**Sign in:**
1. Open `http://restaurant.local`.
2. Type the staff ID and password: the same values the backend was started with (section 4).
3. Optional: "Tên thiết bị" (device name, up to 40 characters, for example "Tablet bếp"). It is stored with the session and shows in the status-change record (section 3), so you can tell devices apart. It is not a secret and proves nothing.
4. Press "Đăng nhập".

**How long it lasts:**
- **16 hours** from sign-in, or until someone presses "Đăng xuất" (the logout button in the top bar of the orders screen) on that device.
- **Reloading the page keeps you signed in** (the session is kept in that browser, for the restaurant site only).
- Other tablets and phones can be signed in at the same time, up to **20** at once. A 21st sign-in ends the oldest session.
- "Đăng xuất" ends only that device's session; the others stay signed in.
- **Every backend restart signs everyone out** (all sessions are deleted at each start). After a restart, a deploy, or a change of `STAFF_ID` or `STAFF_PASSWORD`, staff sign in again. Changing the password and restarting is the way to sign out every device at once (for example after losing a tablet).

**What uses the session and what asks for the password:**
- With the session, no password: price and sold-out changes, adding an item (section 3a), "Đã nhận chuyển khoản", "Chuyển sang tiền mặt", the cancel button and every status change (section 3b).
- **The month export (CSV and both Excel reports) always asks for the ID and password again** ("Nhập lại mật khẩu để xuất file"). A wrong password there doesn't sign you out.

**When the session has ended** (16 hours passed, the backend restarted, or a 21st device signed in): the next staff tap shows the login screen with "Phiên đăng nhập đã hết, vui lòng đăng nhập lại". If the page is opened after the 16 hours (by this device's clock), that screen shows at once. **The tap you just made is not repeated:** sign in, then tap again.

**Other messages on the login screen:**
- "Sai mã nhân viên hoặc mật khẩu": a wrong pair (it counts toward the one-minute lock, section 4).
- "Thử sai quá nhiều lần…": the lock; wait up to 60 seconds.
- "Máy chủ chưa bật đăng nhập nhân viên": the backend was started without a valid staff ID and password (section 4, 403).

**From a terminal (curl):**
- The old headers `X-Staff-Id` and `X-Staff-Password` (section 4) still work on every staff route that took them before (not on logout, which needs the session).
- To get a session token instead, in a terminal where `STAFF_ID` and `STAFF_PASSWORD` are already set (the `read … && export STAFF_ID STAFF_PASSWORD` step of section 4, so nothing lands in your shell history). The token file goes in your home folder, **never in the project**:

  ```bash
  (
    umask 077
    printf '{"id":"%s","password":"%s","deviceLabel":"curl"}' "$STAFF_ID" "$STAFF_PASSWORD" \
      | curl -s -H 'Content-Type: application/json' --data-binary @- \
          http://customer.local/api/staff/login \
      | sed -n 's/.*"token":"\([^"]*\)".*/X-Staff-Session: \1/p' > "$HOME/.staff-session-header"
  )
  [ -s "$HOME/.staff-session-header" ] && echo "signed in" || echo "login failed (wrong pair, locked, or backend down)"
  ```

  (`printf` is built into the shell, so the password doesn't show in `ps`; the body goes to curl on its standard input; the token goes straight into the header file, readable by you only. A password containing `"` or `\` breaks this simple line.) Then use the header file, for example to mark Trà đá sold out:

  ```bash
  curl -X PATCH -H @"$HOME/.staff-session-header" -H 'Content-Type: application/json' \
    -d '{"available": false}' http://customer.local/api/menu/tra-da
  ```

  Sign out and delete the file when done:

  ```bash
  curl -s -o /dev/null -w '%{http_code}\n' -X POST -H @"$HOME/.staff-session-header" http://customer.local/api/staff/logout
  rm "$HOME/.staff-session-header"
  ```

  `204` means ended; `401` means it had already ended. The export never accepts a session: use the password headers (section 4b).

**Limits, plainly:**
- **One shared login for everyone.** There are no per-person accounts. The status-change record (section 3) says which session and device label made a change, not which person.
- **A lost tablet stays signed in** for up to 16 hours, unless someone presses "Đăng xuất" on it, or you change the staff password and restart the backend (which signs every device out).
- **The order list needs the login now.** `GET /api/orders` and the live order stream answer **401 without a staff session** (and a plain `curl http://customer.local/api/orders` without the `X-Staff-Session` header gets 401). Until staff sign in, the restaurant screen shows only the login page and no orders. The password headers are not accepted for these two routes. On your own machine the dev proxy still forwards every `/api/*` route on `customer.local` too (only the hosted Caddyfile has the customer allow-list, `docs/deploy.md` 5.7).
- **Plain HTTP on your wifi:** the password and the session token can be captured by someone on the same network. Use a wifi you trust; use HTTPS when hosted.
- **Anyone on the wifi can keep the login and the export locked** by sending wrong passwords. Signed-in devices keep working; restart the backend (it clears the lock, and also signs everyone out) or wait for it to stop.

**First start of this version:** the `staff_sessions` table is schema step 11. Steps 9 to 13 run together on the first start: stop the backend, make one dated backup (section 3), then start it, then reload the apps (section 3b, "Upgrading to this version").

**Unverified (owner acceptance):** signing in, staying signed in after a reload, the 16-hour expiry and signing in on two devices at once, on your machine and your tablets; agents have not clicked through them.

---

## 4e. Chuyển khoản bằng mã QR của dịch vụ thanh toán

"Chuyển khoản" in the cart now shows **your payment service's own QR picture** (the code you print for the counter). It carries no amount: the page tells the customer the amount to type. Rules: `CLAUDE.md` → "Payment by bank transfer" (no-amount transfer).

**Turn it on:**
1. Get the QR picture from your payment service. Rename it to the picture-name rule: lowercase letters, digits and `-`, starting with a letter or digit, at most 64 characters before the extension, ending `.png`, `.jpg`, `.jpeg` or `.webp`, at most 1 MiB. Use a **neutral** name such as `qr-thanh-toan.png`: every visitor sees the name, so never put an account number, a person's name or a bank detail in it. Never put the picture in the repo.
2. Copy it into the images folder: `cp ~/Pictures/qr-thanh-toan.png backend/data/images/` (use your file's path).
3. Start the backend with `STATIC_QR_IMAGE` set to the file name: it is the last setting the start command of section 4a asks for (type `qr-thanh-toan.png` at its prompt). It is not a secret, but all settings are typed in one place. Stop the backend first if it runs.
4. Check the startup line says `static QR transfer: enabled`. If it says `disabled (missing or invalid: STATIC_QR_IMAGE)`, the name breaks the rule or the file is not in `backend/data/images/`.
5. Open `http://customer.local/api/images/qr-thanh-toan.png` (your name): the picture shows.
6. Open the customer app and add an item to the cart: "Chuyển khoản" can now be chosen. If it is greyed out with "Chuyển khoản chưa được bật", go back to step 4.
7. Scan the QR on the payment page, and the file "Tải mã QR" saves, with your own banking app. **Unverified by agents** (they can't scan). Whether "Tải mã QR" saves the picture on a phone is unverified too: see the phone checklist below.

**What the customer sees:** your sentence with the amount ("Vui lòng chuyển khoản {amount} …"), the QR picture, the line "Chạm vào mã QR để phóng to" under the picture (tap the QR to enlarge it), the "Tải mã QR" button (web only; on an HTTPS page that can share files, a hint about the phone's share menu appears under it), the transfer content to type ("Nội dung chuyển khoản: …") with "Sao chép nội dung", the line "Sau khi chuyển khoản, hãy báo với chủ quán để xác nhận." and a button to switch to cash. **No bank name, account number or account holder** is shown.

**Phone checklist for the QR picture (owner acceptance, UNVERIFIED until you record a result below).** Agents can't use a real phone, so nothing here has been checked. Use an order with "Chuyển khoản" so the payment page shows the QR. Nothing below deletes any data. The share menu needs the **HTTPS** site; on `http://customer.local` there is none.

On the HTTPS site, once on an iPhone (Safari) and once on an Android phone (Chrome):
1. On the payment page, the line "Chạm vào mã QR để phóng to" is under the QR. Tap the QR: it opens full screen.
2. Pinch with two fingers: the QR gets bigger (up to 4 times) and smaller again.
3. Close it with the **"Đóng"** button. (On an iPhone it opens as a full-screen dialog: use "Đóng" or the X at the top. Also try a swipe from the left edge and write down what happens: it is not expected to close the view.) Open it again and try the browser's own back button too: write down what happens (it may leave the payment page).
4. Tap **"Tải mã QR"** (on the page, then again inside the enlarged view). The phone's share menu should open. Pick the option that saves the image ("Lưu ảnh" / "Save image"). If you close the menu instead, nothing should be downloaded and no message should show.
5. Open Photos (iPhone) or the Gallery / Google Photos (Android): is the QR picture there? Write down where it went (it may be in Files or Downloads instead).
6. Open your bank app and read the QR **from the saved picture** (the "scan from gallery" option). Does it show your payee?

On `http://customer.local` (plain http, phone on the same wifi):
7. Tap "Tải mã QR": there is no share menu; the picture should download and a message "Đã tải mã QR về mục Tải xuống của trình duyệt. ..." should appear. Find the file in the browser's downloads.

Record here (date, phone model and system version, browser, what happened for each step 1-7): not yet recorded, so everything above stays **unverified**.

**The transfer content** is the order's items, built by the app: `quantity name`, toppings in brackets, joined by `, `, **without accents**, at most **50 characters** (cut at a whole item and ending `...`), e.g. `2 Xoi thit (Them cha), 1 Tra da`. It is a help for matching, not a proof: the QR is the same for every order, so match a payment in your bank app by items, amount and time.

**How it differs from the old transfer:** no deadline, no countdown, **it never expires**, nothing to renew; the picture is yours, not built by the app; no account text on the page.

**What staff do** (signed in, section 4d; no password prompt):
1. The order arrives "Chưa thanh toán" (chime and "Đơn mới từ … — chờ chuyển khoản"), with its items and amount.
2. When the customer says they paid, check your bank app, then tap **"Đã nhận chuyển khoản"**. It asks "Vui lòng kiểm tra nếu đơn hàng đã được thanh toán"; on Yes the order becomes **"Đã thanh toán"** (`paid`, in the kitchen queue).
3. When it is served, tap "Đánh dấu đã phục vụ" ("Đã phục vụ").
- Or "Chuyển sang tiền mặt" (the customer pays cash; the order becomes "Đang chuẩn bị"), or "Hủy đơn". "Đổi trạng thái" works as on any order (section 3b), including "Đang chuẩn bị" or "Đã phục vụ" directly.
- An unpaid QR-image order stays in the badge until you act on it. A cancelled one can never come back.
- The app never moves money and the bank doesn't tell it anything: a wrong amount, a late or double transfer, and any refund are handled by hand in your bank app.

**Try it:** with the backend started as in steps 1-4, open `http://customer.local` and `http://restaurant.local` side by side: order with "Chuyển khoản" on the first, confirm on the second (signed in). The split-screen demo (section 1) runs on `localhost:8082`, where the local proxy gives it no `/api`, so it can't reach the backend (unverified).

**Change the picture:** save the new one under a **new** file name in `backend/data/images/`, type that name for `STATIC_QR_IMAGE`, restart the backend. Under the same name, browsers may show or save the old picture for up to 5 minutes.

**Keep the images folder safe:** it is public (every file with a picture name in it can be fetched), so it holds only pictures, never backups or other files. Whoever can write it, or change `STATIC_QR_IMAGE`, can swap your QR so customers pay someone else.

**Backups:** the images folder now holds the QR picture: back it up together with `orders.db` (section 3, the `cp -r backend/data/images …` line).

**First start of this version:** steps 9 to 13 run on the first start (9: "Đã phục vụ"; 10: this payment method; 11: staff sessions; 12: the status record) and can't be undone. Stop the backend, make a dated backup, try the upgrade once on a copy of your real `orders.db` (start a backend with `ORDERS_DB=/path/to/copy.db`), then start the real one, **then** reload both apps (a tab left open from before doesn't know "Đã thanh toán" and skips those orders).

---

## 4f. The public customer site: what changes day to day

The customer site on the internet has no website password (the restaurant site still has one, `docs/deploy.md` 5.6). What the owner and staff notice:

**For customers**
- **Their orders stay on their phone.** After ordering, the customer sees their order (and its status) in the banner at the top of the menu, also after a reload or closing the tab. The phone keeps a secret key for each order in the browser (`localStorage`, at most the last 20 orders); only that browser can see the order or switch it to cash. Once an order is finished or cancelled, the phone forgets its key about 24 hours after the order was **placed** (by the customer's own phone clock); an order placed long ago and finished just now is forgotten at once. The banner never lists ended orders.
- **A customer who clears the browser data, uses a private window or changes phone no longer sees their orders.** There is no recovery: they ask staff, who see every order. The same happens when the connection drops just as the order was placed (the shop got the order, the phone never got the key): the order is on your screen but not on the customer's phone, and sending the same order again makes a new one. Tell the customer to ask at the counter.
- **Orders placed before this update** have no key: the customer can't pay or switch them from the phone; staff do it (the buttons on the card).
- **Prices come from the menu, not from the phone.** If you change a price or mark something sold out while a customer has the cart open, their order is refused with "Thực đơn vừa thay đổi. Vui lòng kiểm tra lại giỏ hàng rồi đặt lại:" and the list of what changed (for example "{name} đã hết"). If the app cannot tell what changed, it shows the shorter text "Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra lại giỏ hàng rồi đặt lại." They check the cart and order again. Nothing is wrong.
- **"Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút."** (HTTP 429, "too many orders"): one address sent more than 20 orders in 10 minutes, or all customers together reached 60 orders in 10 minutes. **Tell the customer to wait a few minutes and try again, or order at the counter.** If it happens during a normal busy hour, everyone on the shop's own wifi shares one address and one limit of 20 per 10 minutes: ask customers to use mobile data, or raise the numbers (a code change). A phone that was refused is not counted again while it is refused, so waiting does not make it longer.
- **"Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền mặt hoặc thử lại sau."** (HTTP 503, "transfer busy"): more than 30 "Chuyển khoản" orders are waiting for payment in total, or more than 5 from one address. **Cancel or move on the unpaid transfer orders on your screen** (a cancel, "Đã nhận chuyển khoản" or "Chuyển sang tiền mặt" frees a place), or ask the customer to pay cash. Cash orders are never refused by this.
- **"Bạn có đơn đang chờ thanh toán. ..."** (the "Thanh toán" button in the cart is off): this phone has a "Chuyển khoản" order you haven't confirmed yet. The customer can order again as soon as you confirm the payment, cancel the order or switch it to cash. The customer can also switch it to cash on its payment page; then collect the cash. Unpaid cash orders don't block. **Confirm transfers promptly, and clear the waiting column at the end of the day**: these orders never expire, so a forgotten one keeps that customer blocked. It is a reminder, not protection: another phone or a private window gets round it.
- If the live connection is refused ("too many open streams") the customer's page checks for updates every 15 to 30 seconds instead; nothing to do.

**For staff**
- **Sign in first.** The restaurant screen shows orders only after the staff login (the order list needs a staff session). After the update, and after every backend restart, every tablet shows the login screen once.
- **Reload every tablet** (hard refresh, Ctrl+Shift+R) after the update, then sign in. A tablet left open from before gets 401 on the order list and retries every 2 seconds until it is reloaded.
- **Fake orders can appear** on a public site: a customer's cash order rings the chime like any other. Cancelling a fake order does not free the 60-orders-per-10-minutes ceiling. If real customers get "Bạn đặt đơn hơi nhanh" for a long time, look for a run of fake orders; the backend log has one line, `global order ceiling reached`, at most once per 10 minutes. Restarting the backend clears the counters (they are in memory), and signs staff out. Cancel the fake orders in the restaurant app. **To stop a flood quickly**, put the website password back on the customer host (the rollback in `docs/deploy.md` 7.3, "Rolling the Caddyfile back", or 11a.6 if you use Docker, where you edit the Caddyfile in your repository and send it again, because the copy on the server is overwritten by the next rsync): it is safe once the new backend is running. Customers then get the password prompt on their next request, until you remove it again.

**Before you update (read the step 13 note first)**
1. The new backend runs **schema step 13** on its first start: it adds one column and one index to `orders`, no existing order changes, and it can't be undone, so make the dated backup first (section 3). On a database that has not seen steps 9 to 12, they all run together.
2. Order: stop the backend, dated backup, start the new backend, **then** reload the apps. For a **hosted** server the order is longer and the Caddyfile goes last: `docs/deploy.md` 7.3 (or 11a.6 with Docker).
3. The backend needs a valid `STAFF_ID` and `STAFF_PASSWORD`: without them nobody can sign in and no orders are shown (section 4d).
4. To go back, never roll back only the program: restore the dated backup and use the old web builds together with the old program. On a hosted server, never roll back while the customer site has no password (`docs/deploy.md` 7.3).

**Unverified (owner acceptance):** all of the above in a real browser and on a real server; agents have not clicked through it. Whether the live connection with the order key works on an iPhone through the proxy is also unverified.

---

## 5. Proxy, local names and phones

**Caddy:**
- It runs as a system service on port 80. It sends `customer.local` → `localhost:8080`, `restaurant.local` → `localhost:8081`, and `/api/*` → `localhost:3000` (with `/api` removed).
- Don't also run `caddy run` by hand; port 80 can only have one listener.
- Status: `systemctl is-active caddy`. Logs: `sudo journalctl -u caddy -f`.

**nginx instead** (foreground, stop Caddy first):

```bash
sudo systemctl stop caddy
sudo nginx -c $PWD/dev/nginx.conf -p $PWD
# stop it:
sudo nginx -c $PWD/dev/nginx.conf -p $PWD -s stop
```

**Request size:** both proxies refuse request bodies over **64 KB** on `/api/*`. The limit lives in the proxy config, so changing it means editing `dev/Caddyfile` (or `dev/nginx.conf`) and reloading.

**Backend address:**
- It listens on **`127.0.0.1:3000` only** (this machine), so other devices can't go around the proxy.
- `BIND_ADDRESS=0.0.0.0` changes that; only use it behind a firewall.
- Check with `ss -ltn | grep 3000`.

**Local names on the laptop** (one time): `sudo tee -a /etc/hosts <<< "127.0.0.1  customer.local  restaurant.local"`

**Phones on the same wifi (iOS):**
- One-time setup is in the `local-ops` skill (`.claude/skills/local-ops/SKILL.md`, "Mobile access on the same wifi (iOS)") and in the steps below.
- Port 80 must be open: `sudo ufw allow 80/tcp`.
- Check from the laptop: `avahi-resolve -n customer.local` should print your LAN address.
- After changing wifi, restart the mDNS services (section 2).
- The service runs `/usr/local/lib/food-orders/mdns-publish.sh`, a root-owned copy of `dev/mdns-publish.sh`, as a dynamic non-root user. **Before you run `sudo install` or `sudo cp`, read `dev/mdns-publish.sh` (19 lines) and `dev/food-orders-mdns@.service`, or run `git diff` on them:** the copy runs with the rights the unit gives it, and anything that edited the repo files as you would otherwise be installed as root. Install (one time):

  ```bash
  sudo install -d -m 755 -o root -g root /usr/local/lib/food-orders
  sudo install -m 755 -o root -g root dev/mdns-publish.sh /usr/local/lib/food-orders/mdns-publish.sh
  sudo cp dev/food-orders-mdns@.service /etc/systemd/system/
  sudo systemctl daemon-reload
  sudo systemctl enable --now 'food-orders-mdns@customer.local' 'food-orders-mdns@restaurant.local'
  ```

- **Migrating an old install** (the old unit ran the script from a folder under `/home/<login>/`): stop and disable the old instances, then install as above.

  ```bash
  sudo systemctl disable --now 'food-orders-mdns@customer.local' 'food-orders-mdns@restaurant.local'
  # then all five install lines above (the last one enables and starts both)
  ```

- Check: `systemctl status 'food-orders-mdns@customer.local'` is active, and `ps -o user= -C avahi-publish` does not print `root` (a number or a temporary name is fine). If avahi refuses the dynamic user, delete `DynamicUser=yes` from the unit (it then runs as root with the same sandbox options). Unverified until you check on your laptop.

---

## 6. Checks

Run these from the project folder. `make check` runs them all, in the same order as CI.

| Command | What it does |
|---|---|
| `make check` | Everything below. Run it before committing. |
| `make format-check` | Reports Dart files that aren't formatted (changes nothing). |
| `make format` | The only target that rewrites files: formats all Dart code. |
| `make analyze` | Flutter analyzer, strict. |
| `make test` | Flutter app tests. |
| `make backend-analyze` | Backend analyzer, strict. |
| `make backend-test` | Backend tests. The first run downloads a prebuilt SQLite, so it needs network. |
| `make boundaries` | Checks that the customer and restaurant apps don't import each other. |
| `make bootstrap` | `flutter pub get` plus `dart pub get` in `backend/`. |
| `make hooks-install` / `make hooks-uninstall` | Turn on or off the optional git hook that checks formatting before each commit. |

---

## 7. CI today

- GitHub Actions runs `make check` on pushes to `main` and on every pull request (`.github/workflows/ci.yml`). A push to a PR branch is now designed to trigger exactly one run (via `pull_request`), not two: before `ci-dependabot-and-triggers` landed, `on: push` (all branches) plus `on: pull_request` ran the same gate twice for every PR branch push.
- **Dependabot** (`.github/dependabot.yml`) checks weekly for updates to GitHub Actions (`/`) and the Dart packages in `/` (the Flutter app) and `/backend`, each capped at 3 open pull requests. Every Dependabot PR runs the same `make check` gate as any other PR. It does **not** bump the Flutter version in `ci.yml` (`flutter-version`) — see the comment next to that line; the owner updates it by hand together with their local Flutter. A `sqlite3` bump (in `backend/pubspec.yaml`) changes the precompiled binary its build hook downloads, so that PR always needs a human look before merging — never auto-merge it.
- **Build job (`ci-build-artifacts`):** after `check` passes, a second job `build` runs `bash deploy/build.sh` (both web apps), compile-checks the backend with `dart build cli` (not `dart compile exe`, which refuses the `sqlite3` build hook; the bundle is **not** uploaded), checks the web builds for `.env*` files and the words `STAFF_ID` / `STAFF_PASSWORD`, then uploads `customer-web` and `restaurant-web` as separate artifacts kept 7 days. Only `contents: read`, no secrets. **Unverified until pushed:** this job has never run on GitHub, so the artifacts and their `index.html` are not confirmed yet.
- The GitHub remote is `origin` → `https://github.com/longlh-non/food_orders.git` (from `git remote -v`).
- **At the time of writing (2026-11-19):** two commits are pushed, the latest being `de44cc3` "App demo 1st version". `git status -sb` showed `main...origin/main`, so nothing is waiting to be pushed.
- Work done after that commit is still uncommitted on this laptop, and CI checks it only once you commit and push it.
- `git status` shows what's uncommitted. Agents never commit or push unless you ask.
- **Unverified until the owner pushes:** that a PR branch push now starts exactly one run, and that Dependabot opens its weekly pull requests.

---

## 8. Deploy (CD) status

**Deploy guide:** the step-by-step server guide is `docs/deploy.md` (written, **not yet followed on a real VM, so unverified**). It covers the VM, firewall, Caddy and the restaurant's shared password (the customer site has none), the customer allow-list, the release order for the public customer site, the backend service, DNS, releases and backups. Going to the public internet is covered there; this runbook is for your own machine.

**Docker alternative:** `docs/deploy.md` section 11a ("Running with Docker") describes running Caddy and the backend in containers instead of the systemd setup, using the files in `deploy/docker/` and `backend/Dockerfile`. Status: **files written, not run** (no agent ran Docker; unverified until you do it). Pick one path per machine.

**Automatic CD is not built yet.** CI builds both web apps and compile-checks the backend (section 7, unverified until pushed and run on GitHub), but nothing is deployed from it; releases are by hand as in `docs/deploy.md`. Note the backend is built with `dart build cli` (not `dart compile exe`), on the VM, so its CPU architecture matches. HOST1 (provider) and HOST2 (domain) are still open owner decisions. The decisions so far are in `docs/ci-cd-decisions.md`. The cards in `docs/tasks/`:

| Card | What it adds |
|---|---|
| `ci-dependabot-and-triggers` | CI runs once per change; weekly dependency-update pull requests. |
| `ci-build-artifacts` | CI builds both web apps and compile-checks the backend after the checks pass (web builds uploaded; backend binary not, D5). |
| `deploy-production-config` | Production Caddy config, services, backups for the server. |
| `deploy-demo-access-gate` | A shared password on the public demo. |
| `deploy-runbook` | `docs/deploy.md`, the server guide (links here); landed, unverified on a real server. |
| `cd-server-deploy-script` | A deploy script on the server: back up, switch release, health check, roll back. |
| `cd-github-deploy-workflow` | Deploy from GitHub when you push a version tag, after your approval. |

Status (2026-11-23): the first five cards are done (in `docs/tasks/done/`); only `cd-server-deploy-script` and `cd-github-deploy-workflow` are still open. The open ones update sections 7 and 8 here when they land.

---

## 9. Configuration reference

**Environment variables** (backend; an empty value counts as unset):

| Variable | Default | Effect |
|---|---|---|
| `ORDERS_DB` | `backend/data/orders.db` | The database file to use. |
| `IMAGES_DIR` | `backend/data/images` | The menu pictures folder (created on start). |
| `STAFF_ID` | unset (staff routes off) | The shared staff ID: 1–64 printable ASCII characters (section 4). |
| `STAFF_PASSWORD` | unset (staff routes off) | The shared staff password: at least 12 printable ASCII characters (section 4). Both must be set for staff routes to work. |
| `STAFF_TOKEN` | — | No longer used; ignored. If it's set, the backend prints a note at start. |
| `SHOP_NAME`, `SHOP_TAX_CODE`, `SHOP_ADDRESS`, `SHOP_LOCATION`, `SHOP_REPRESENTATIVE` | unset (summary report off) | The shop details on the summary report; all five needed (section 4a). |
| `BANK_BIN`, `BANK_ACCOUNT`, `BANK_ACCOUNT_NAME`, `BANK_NAME` | unset (old bank transfer off) | The bank account for the old QR-with-amount transfer (suspended for new orders); all four needed (section 4a). |
| `STATIC_QR_IMAGE` | unset ("Chuyển khoản" off, cash only) | The file name of your payment QR picture in the images folder (section 4e). |
| `BIND_ADDRESS` | `127.0.0.1` | Where the backend listens. Keep the default unless you're behind a firewall. |
| `TRUSTED_PROXIES` | `127.0.0.1,::1` | Whose `X-Forwarded-For` the backend believes, for the per-client order limit. A comma-separated list of plain IP addresses (no range such as `10.0.0.0/8`, no port); one bad entry makes the backend print `TRUSTED_PROXIES is invalid, using the default` and use the default. On your own machine leave it unset: Caddy and nginx run on the same machine. Docker sets it to the Caddy container's address (`docs/deploy.md` 11a.3); on a systemd server leave it out (`docs/deploy.md` 5.5). The startup line `trusted proxies: <count>` shows how many are trusted. |

**Files and folders:**

| Path | What |
|---|---|
| `backend/data/orders.db` | Orders and the menu (git-ignored). |
| `backend/data/orders.YYYY-MM-DD-HHMM.db` | Your dated backups. |
| `backend/data/images/` | Menu pictures and the payment QR picture (git-ignored, public: pictures only). |
| `dev/Caddyfile` → `/etc/caddy/Caddyfile` | Proxy config: edit the first, copy it to the second, reload. |
| `dev/nginx.conf` | The nginx alternative. |
| `dev/mdns-publish.sh`, `dev/food-orders-mdns@.service` | The phone names (mDNS). |
| `docs/ci-cd-decisions.md` | Your CI/CD decisions. |

**Ports and addresses:**

| Port | What | Open it at |
|---|---|---|
| 80 | Caddy (or nginx) | http://customer.local, http://restaurant.local |
| 3000 | Backend (this machine only) | via the proxy: `/api/...` |
| 8080 | Customer app (dev server) | via the proxy |
| 8081 | Restaurant app (dev server) | via the proxy |
| 8082 | Split-screen demo | http://localhost:8082 |

---

## 10. Known gaps (not verified by an agent)

- **Hot reload:** whether `r`/`R` work on `-d web-server` without the Dart Debug Chrome extension (section 2).
- **Restore:** restoring a backup on your real database (section 3).
- **Proxy, mDNS and services:** the Caddy and nginx reloads, mDNS and the systemd services. Agents can't run `sudo`.
- **Phones:** anything on the iPhone.
- **Order store:** the "storage full" clean-up on real data.
- **Bank transfer QR:** scanning it with a real banking app (right account and amount), and the 5-minute expiry and renew flow on real phones (section 4a).
- **Payment QR picture:** scanning it, and the file "Tải mã QR" saves, with your own banking app; whether that download works on an iPhone (section 4e).
- **Public customer site:** the whole of section 4f on a real server (the allow-list, the per-client limit with two phones, the real client address, the customer's orders on their phone across reloads and a second phone). Nothing in it was run against a real browser or server by an agent.
- **Staff login:** signing in, the 16-hour session and several devices at once on your tablets (section 4d).
- **Statuses:** the status picker, the confirmations and re-downloading a report after a status change (section 3b).
- **Excel reports:** how Excel shows them compared with your sample files (section 4b).
- **Languages:** the wording of 9 of the 10 languages (section 4c), that the globe picker works on real phones, and that Lao, Chinese, Japanese, Korean and Russian text draws without missing characters in a browser.
- **Unpaid transfer blocks a new order (customer site, section 4f):** on a real phone, order by transfer, see the cart blocked, confirm it on the tablet, and order again without reloading.
- **First-visit language question (customer site):** in a private window it appears, a pick survives a reload and it isn't asked again; the browser's back button closes it and keeps Vietnamese; all 10 names draw correctly on a phone on mobile data (fonts load on demand, so some may show as boxes for a moment); a screen reader reads the title and the selected language.
- **Generated language files on CI:** `app_localizations*.dart` were generated with Flutter 3.50.1 locally; CI pins 3.47.7. Whether the checks give the same result there is unverified until CI runs.
