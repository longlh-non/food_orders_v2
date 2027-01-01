# Deploy guide: food_orders on a free always-on VM

> Note (2026-11-25): HOST1 is now **DigitalOcean**, which is a paid Droplet, not a free always-on VM. The "free VM" wording in this title and in section 1 is the original decision record, kept as written (apart from two pointers to DigitalOcean); for the chosen provider read 3.3 and 11b.

This is the owner's step-by-step guide to put the customer and restaurant apps on the public internet. **Nothing here has been run by an agent.** Agents cannot create cloud accounts, run `sudo`, or reach a server. Every step is "unverified" until you have done it on the real VM (see section 12).

Related: `docs/runbook-local.md` (running on your own laptop; section 8 there is the deploy status), `docs/ci-cd-decisions.md` (decisions), and the files in `deploy/` that this guide uses: `Caddyfile`, `food-orders-backend.service`, `build.sh`, `backup.sh`.

Placeholders you must replace: `customer.example.com`, `restaurant.example.com` (your domain), `SERVER_IP` (the VM's public address), `SSH_USER` (the login name on the VM; `ubuntu` on most Ubuntu images). Never paste real passwords, keys or hashes into this file or anywhere in the repo.

Conventions: commands starting with `sudo` change the server and are run by you on the VM. Lines under "On your laptop" run on your own machine.

---

## 1. Decision record: why a VM and not a PaaS free tier

The app needs three things at once: the server must be **always on** (the restaurant screen listens to a live stream, SSE), it needs a **persistent disk** (SQLite file and menu pictures), and it must keep **one long-lived connection per client**. Findings (third-party sources as of 2026-11-09, **second-hand: confirm on each provider's official page before relying on them**):

| Option | Why not |
|---|---|
| Render free web service | Sleeps after about 15 minutes idle; no persistent disk, so the SQLite file would be lost; the SSE connection drops. |
| Railway | A one-time trial, not a free tier. |
| Fly.io | No free tier for new organizations. |
| Koyeb free | Scales to zero and has no volume. |
| **Always-free VM (Oracle Cloud Always Free, Google Cloud e2-micro)** | Always on, real disk, you control the process. This was the chosen kind of hosting on 2026-11-09; HOST1 later became DigitalOcean (see the note under the title and 3.3). |

Owner decisions already made (2026-11-13, recorded in `docs/ci-cd-decisions.md`):
- **HOST3 = A:** one shared username and password (Caddy basic auth). This is not per-user login. Since decisions PS-17 and PS-18 (2026-12-04) it covers the **restaurant host only**; the customer host is public, with no website password.
- **HOST5 = backups yes:** database and pictures, with a restore rehearsal (section 9).

**Still open, the owner decides:**
- **HOST1:** decided on 2026-11-25: **DigitalOcean** (section 3.3 and 11b). Oracle and Google (3.1, 3.2) stay as written, for reference.
- **HOST2:** the domain name (section 6).

On the systemd path described in sections 5 to 7, Caddy and the backend run directly on the VM, with no Docker. Docker is an **alternative** to that path (decision DOCKER1), described in section 11a; pick one. Deploys are by hand for now; the automatic deploy cards (`cd-server-deploy-script`, `cd-github-deploy-workflow`) are not built.

---

## 2. What ends up on the server

```
internet --443/80--> Caddy (HTTPS, static files; shared password on the restaurant host only)
                       |-- /var/www/food-orders/customer    (web build)
                       |-- /var/www/food-orders/restaurant  (web build)
                       '-- /api/*  -->  backend on 127.0.0.1:3000 (this machine only;
                                        the customer host forwards only the customer routes)
backend bundle:  /opt/food-orders/bundle/bin/server        (root-owned, read-only to the service)
database:        /var/lib/food-orders/orders.db            (service user only, mode 700 folder)
pictures:        /var/lib/food-orders/images/
backend secrets: /etc/food-orders/backend.env              (STAFF_ID, STAFF_PASSWORD; mode 600)
gate secrets:    /etc/caddy/food-orders-auth.env           (restaurant gate: user + password hash; mode 600)
backups:         /var/lib/food-orders/backups/
```

Only ports **22 (SSH), 80 and 443** are ever opened. **Port 3000 is never opened**: the backend listens on `127.0.0.1` only (its default; the unit does not set `BIND_ADDRESS`, and for the systemd path you must never add `BIND_ADDRESS=0.0.0.0`; the one exception is inside the Docker image, see section 11a.4). The proxy is what limits request size to 64 KB, adds the restaurant password and, on the customer host, lets only the customer routes through, so nothing may reach the backend around it.

---

## 3. Provider steps (HOST1: DigitalOcean, see 3.3)

**Pick one.** The choice also decides the CPU architecture, which matters because the backend is built **on the VM** (section 5.4): Oracle's free ARM machines (Ampere) are **arm64**; Google's e2-micro is **x86_64**. A program built on one does not run on the other. The web builds are plain files and do not care.

All facts below are **second-hand and dated 2026-11-09. Confirm limits, regions and prices on the official pages (Oracle Cloud "Always Free resources", Google Cloud "Free Tier") before you create the account.** Both need a payment card at signup.

### 3.1 Oracle Cloud Always Free

- Official page to check first: Oracle Cloud Infrastructure "Always Free Resources".
- Card needed for signup (identity check). Choose your **home region** carefully: it cannot be changed later, and Always Free resources live in the home region. For a user in Vietnam a nearer Asia region (for example Singapore) may exist, but **availability of the free shape in that region must be checked at signup**; popular regions sometimes have no free capacity ("out of capacity" when creating the instance; retry later or pick another availability domain).
- Shapes (second-hand): an Ampere A1 ARM instance (small free allowance of OCPUs and RAM) or a tiny x86 micro instance. Prefer the ARM one for RAM, accepting arm64.
- **Idle reclamation:** Oracle may reclaim Always Free instances it sees as idle for a long period (second-hand: low CPU, network and memory use over about a week). See section 10.
- Steps:
  1. Create the account and sign in to the console.
  2. Compute > Instances > Create instance. Image: **Ubuntu 24.04** (or the current LTS). Shape: the Always Free one (the console labels it).
  3. Networking: a public IPv4 address. Put the instance in a virtual cloud network (VCN) with a public subnet (the wizard can create one).
  4. SSH keys: paste the **public** key from step 4.1 below. Never upload the private key.
  5. Create. Note the public IP (`SERVER_IP`). In the console, make sure the IP is a **reserved** public IP if the console offers it for free, so a stop/start does not change it (confirm the pricing page).
  6. Cloud firewall (VCN > subnet > Security List, or a Network Security Group): ingress rules **TCP 22, 80, 443** from `0.0.0.0/0`. **Do not add a rule for 3000.**
  7. Second-hand gotcha: Oracle's Ubuntu images have had built-in `iptables` rules that reject everything except SSH, even after the cloud rules are open. Check with `sudo iptables -L INPUT -n --line-numbers` on the VM; if you see a `REJECT` rule above where your 80/443 rules would be, ask before editing it (do not flush the table). A common fix is inserting `ACCEPT` rules for 80 and 443 above it; mixing this with `ufw` needs care, so pick one tool. This is the one place this guide cannot tell you the exact line without seeing the output.

### 3.2 Google Cloud e2-micro

- Official page to check first: Google Cloud "Free Tier" (the Compute Engine "e2-micro" entry).
- Second-hand: one e2-micro per month free in certain **US regions only** (for example us-west1, us-central1, us-east1), 1 GB RAM (tight: see the swap note in section 5.4), a small free standard-persistent-disk allowance, and a monthly outbound-traffic allowance; a **static external IP can cost extra** (and an ephemeral one changes when the VM is stopped). From Vietnam, expect higher latency than a nearby region. Billing must be enabled (card) and a free trial may be offered separately.
- Steps:
  1. Create a project, enable billing and the Compute Engine API.
  2. Compute Engine > VM instances > Create. Machine type **e2-micro**, a free-tier region, boot disk **Ubuntu LTS** with the standard persistent disk (not the more expensive types), size within the free allowance.
  3. Firewall: tick "Allow HTTP traffic" and "Allow HTTPS traffic" (they create rules for ports 80 and 443). SSH (22) is allowed by the default network rule. **Create no rule for 3000.**
  4. Add your SSH **public** key in the VM's "SSH keys" metadata (step 4.1).
  5. Optional but recommended: reserve a static external IP (VPC network > IP addresses), after reading its price on the official pricing page. Without it, the address may change whenever the VM restarts and you must update DNS.
  6. Note the external IP (`SERVER_IP`).

### 3.3 DigitalOcean (chosen as HOST1, 2026-11-25)

The owner chose a DigitalOcean Droplet. It is not an always-free VM: check DigitalOcean's current plans, prices and any trial credit on their site before you create the account. The step-by-step walkthrough, with Docker, a checklist for every deployment and the domain setup, is **section 11b**. Per 11a.1, sections 1 to 4, 6, 8 and 11 apply as written (use the Docker version of the checks, 11a.7); section 9 is replaced by 11a.8 (Docker backups); section 10 is Oracle-specific (keep-alive), and only its "lost VM" part carries over, with the Docker paths of 11a.8. Sections 5.5, 5.6 and 5.9 are still read as references (value rules, gate password, slowing guessing). Sections 5 and 7 are the systemd path and are not used, except the swap file of 5.4 and the web build of 7.1. The Docker file paths are in 11a. The first-install order is in 11b.1.

---

## 4. First login and firewall

### 4.1 SSH key (on your laptop)

```bash
ssh-keygen -t ed25519 -C "food-orders-vm" -f ~/.ssh/food_orders_vm
cat ~/.ssh/food_orders_vm.pub     # this PUBLIC line is what you paste into the provider's console
```

Keep `~/.ssh/food_orders_vm` (the private key) on your laptop only. Never commit it or paste it anywhere.

```bash
ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP
```

### 4.2 Update the system and turn on `ufw` (on the VM)

Follow the order exactly. The SSH rule goes **before** `ufw enable`, otherwise you lock yourself out.

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y ufw rsync sqlite3 curl git unzip
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw limit 22/tcp          # allow SSH, but rate-limit repeated new connections
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw show added            # check: only 22, 80, 443
sudo ufw enable
sudo ufw status verbose
```

Keep this SSH window open and, from a **second** terminal, confirm you can still log in before you close the first. Do not run `sudo ufw allow 3000`. (On Oracle, read the iptables gotcha in 3.1 first: it can interact with `ufw`.)

Optional, plain HTTP/3 uses UDP 443: skip it; HTTPS over TCP works everywhere.

Cloud images usually have password SSH login off already. Leave it off, and check what the SSH server really uses:

```bash
sudo sshd -T | grep -Ei 'passwordauthentication|permitrootlogin|kbdinteractiveauthentication'
```

Expect `passwordauthentication no`, `kbdinteractiveauthentication no` and `permitrootlogin no` (or `prohibit-password`). If not, fix it in `/etc/ssh/sshd_config.d/` and keep a second SSH window open while you test. Ubuntu installs security updates automatically by default (`unattended-upgrades`); check with `systemctl status unattended-upgrades`.

---

## 5. Server setup

### 5.1 Install Caddy

Install Caddy from its **official** instructions for Debian/Ubuntu (https://caddyserver.com/docs/install), which add Caddy's apt repository. Verify the repository's signing key fingerprint against the one on the official page before you trust it, and never pipe a downloaded script into a shell (`curl ... | sh`). Then:

```bash
caddy version
systemctl is-active caddy
```

**Version note:** `deploy/Caddyfile` was checked on **Caddy 2.6.2** (before the customer allow-list and the removal of the customer password; the current file has not been run through Caddy), which uses the directive name `basicauth`. The apt repository may install a newer Caddy. On newer Caddy, `basicauth` still works as a deprecated alias; if `caddy validate` (5.7) complains, rename it to `basic_auth` in your server copy of the Caddyfile. Do not change anything else because of the version.

Caddy runs as a systemd service as its own user `caddy` and binds 80/443 itself.

### 5.2 Install the Dart SDK

Install the Dart SDK for **your VM's architecture** from the official instructions (https://dart.dev/get-dart, the Linux/apt method or the zip), again checking the signing key or checksum on the official page and not piping a script to a shell. The backend needs SDK `^3.13.0` or newer (`backend/pubspec.yaml`); the version you develop with is 3.14. Check:

```bash
dart --version
uname -m        # x86_64 or aarch64: the backend must be built here, not on your laptop
```

### 5.3 Service user and folders

```bash
sudo useradd --system --no-create-home --shell /usr/sbin/nologin food-orders
sudo mkdir -p /var/lib/food-orders/images
sudo chown -R food-orders:food-orders /var/lib/food-orders
sudo chmod 700 /var/lib/food-orders /var/lib/food-orders/images
sudo mkdir -p /etc/food-orders /opt/food-orders /var/www/food-orders/customer /var/www/food-orders/restaurant
sudo chown -R "$USER":"$USER" /var/www/food-orders
```

(The `/opt/food-orders` folder is made world-readable in 5.4 after its `chown`.)

The images folder must exist and belong to `food-orders` **before** the first start: the unit makes it read-only to the service, so the backend cannot create it itself. `/var/www/food-orders` belongs to your login so `rsync` can fill it without `sudo`; Caddy only needs to read it.

### 5.4 Build the backend on the VM

`dart compile exe` does **not** work for this backend: the `sqlite3` package uses a build hook, and `dart compile` refuses it ("does not support build hooks"). Use `dart build cli`, which produces a **bundle**: `bin/server` plus `lib/libsqlite3.so` and `lib/libdartaotserver.so`. The program needs those `.so` files beside it, so the whole bundle is installed, not just `server`.

Get the backend source onto the VM, from your laptop (excludes the database and caches):

```bash
# On your laptop, from the project root:
ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP 'mkdir -p ~/food-orders-src'
rsync -a --exclude data/ --exclude .dart_tool/ --exclude build/ \
  -e "ssh -i ~/.ssh/food_orders_vm" backend/ SSH_USER@SERVER_IP:~/food-orders-src/backend/
rsync -e "ssh -i ~/.ssh/food_orders_vm" deploy/food-orders-backend.service deploy/backup.sh deploy/Caddyfile \
  SSH_USER@SERVER_IP:~/food-orders-src/
```

Build and install (on the VM). The first build downloads a precompiled SQLite, so it needs network access:

```bash
cd ~/food-orders-src/backend
dart pub get          # uses the committed pubspec.lock; do not run `dart pub upgrade`
dart build cli -t bin/server.dart -o "$HOME/food-orders-build"
ls "$HOME/food-orders-build/bundle/bin/server" "$HOME/food-orders-build/bundle/lib" && \
sudo mkdir -p /opt/food-orders/bundle && \
sudo rsync -a --delete "$HOME/food-orders-build/bundle/" /opt/food-orders/bundle/
sudo chown -R root:root /opt/food-orders
sudo chmod -R go+rX /opt/food-orders
```

The bundle is root-owned: the service user can run it but not change it, and `go+rX` lets it read and run the files. If `dart build cli -o` refuses because the output folder already exists, remove that one folder by its full name (`rm -r ~/food-orders-build`, typed out, with no variables) and run the build again.

**e2-micro (1 GB RAM):** the build may run out of memory. If it does, add a swap file first (one-time):

```bash
sudo fallocate -l 1G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
```

(Make it permanent by adding `/swapfile none swap sw 0 0` to `/etc/fstab` with `sudoedit /etc/fstab`; a typo there can stop the VM booting, so double-check.)

### 5.5 Backend secrets (`backend.env`)

Create the file empty with the right owner and mode **before** typing secrets into it:

```bash
sudo install -m 600 -o food-orders -g food-orders /dev/null /etc/food-orders/backend.env
sudoedit /etc/food-orders/backend.env
```

Contents (your own values; see `CLAUDE.md` "Staff ID and password": the ID is 1-64 plain printable characters, the password at least 12, no Vietnamese accents; get a random one with `openssl rand -hex 12`):

```
STAFF_ID=your-staff-id
STAFF_PASSWORD=your-long-random-password
```

Optional shop and bank transfer values (`SHOP_NAME`, `SHOP_ADDRESS`, `SHOP_TAX_CODE`, `SHOP_REPRESENTATIVE`, `SHOP_LOCATION`, and `BANK_NAME`, `BANK_BIN`, `BANK_ACCOUNT`, `BANK_ACCOUNT_NAME`) go in the same file. The `BANK_*` values only serve orders already stored with the old QR-with-amount transfer, which is suspended for new orders. See `backend/lib/shop_settings.dart` for the rules.

**The payment QR image (`STATIC_QR_IMAGE`, optional).** The "Chuyển khoản" choice in the cart shows the payment service's QR picture. It needs no `BANK_*` value. On a **first install**, only add the line of step 2 now and do steps 1 and 3 after 5.8 (the service doesn't exist yet); later changes: as written.

1. Copy the picture into the images folder under a **neutral** name that follows the picture-name rule (lowercase letters, digits and `-`, starting with a letter or digit, at most 64 characters before the extension, ending `.png`, `.jpg`, `.jpeg` or `.webp`, at most 1 MiB), for example `qr-thanh-toan.png`. Never use a name with an account number, a person's name or a bank detail: the name is shown to every visitor. Copy it to the VM as for the menu photos (the `rsync` line in 5.8), then:

   ```bash
   sudo cp ~/photos/qr-thanh-toan.png /var/lib/food-orders/images/
   sudo chown food-orders:food-orders /var/lib/food-orders/images/qr-thanh-toan.png
   sudo chmod 644 /var/lib/food-orders/images/qr-thanh-toan.png
   ```

2. Add the line `STATIC_QR_IMAGE=qr-thanh-toan.png` (your file name) to `/etc/food-orders/backend.env` with `sudoedit`.
3. `sudo systemctl restart food-orders-backend`, then `sudo journalctl -u food-orders-backend -n 30 --no-pager` must show `static QR transfer: enabled`. `disabled (missing or invalid: STATIC_QR_IMAGE)` means the name breaks the rule or the file isn't in the folder.

The images folder is covered by the existing backup (section 9: `images-DATE.tar.gz`). The unit makes it read-only to the service, so the backend can't change the picture. **Whoever can write that folder or change `STATIC_QR_IMAGE` can swap the payee QR so customers pay someone else**: keep it owner-only (mode 700, as in 5.3). The folder is public: it holds only pictures; never point `IMAGES_DIR` at the data folder and never put database backups in it. To change the QR, save the new picture under a **new** file name, change `STATIC_QR_IMAGE` and restart (browsers keep a picture for up to 5 minutes under the same name). Only you can check the picture is the right one, by scanning it with your own banking app (unverified by agents).

**`TRUSTED_PROXIES` on systemd: leave it out** (or set exactly `127.0.0.1,::1`, which is the default). Caddy runs on the same machine and reaches the backend from `127.0.0.1`, so the default is right. The value `172.30.0.10` in `deploy/docker/backend.env.example` is for the **Docker stack only** (the Caddy container's address). Copying it into a systemd `backend.env` would make the backend ignore `X-Forwarded-For`, and every customer would share one rate-limit bucket (20 orders per 10 minutes for all of them). The value is a comma-separated list of plain IP addresses; a range (`10.0.0.0/8`), an address with a port (`1.2.3.4:80`) or any other bad entry makes the backend print `TRUSTED_PROXIES is invalid, using the default` and use the default. After a start, `sudo journalctl -u food-orders-backend -n 30 --no-pager` shows `trusted proxies: 2` (the default is two addresses; the Docker value gives `trusted proxies: 1`).

This staff password is **different** from the shared website password in 5.6. Never commit either, and keep them in a password manager. The file lives on the server only.

### 5.6 The shared website password (Caddy gate, HOST3)

All of the **restaurant** site, including `/api/*` and the live stream, sits behind one shared username and password. The **customer** site has none: it is public on the internet on purpose (PS-17), and the backend protects it (see section 11). Make the hash on the VM (the password is typed at a prompt, never on the command line):

```bash
caddy hash-password          # type the password twice; copy the line starting with $2a$
sudo install -m 600 -o root -g root /dev/null /etc/caddy/food-orders-auth.env
sudoedit /etc/caddy/food-orders-auth.env
```

Contents (single quotes keep the `$` signs):

```
FOOD_ORDERS_AUTH_USER=demo
FOOD_ORDERS_AUTH_HASH='$2a$14$...the line you copied...'
```

Give Caddy that file through a systemd drop-in:

```bash
sudo systemctl edit caddy
```

In the editor, add exactly:

```
[Service]
EnvironmentFile=/etc/caddy/food-orders-auth.env
```

Save, then **restart** (not reload) Caddy when you finish 5.7, because environment values are read at start. If both values are unset, every request gets 401 (it fails closed); if only the hash is unset, Caddy refuses to load the file, and because both hosts are in that one file, **that also stops the public customer site**. Use a long random password (20 or more characters, for example `openssl rand -base64 18`): the hash is costly to compute, so many wrong guesses cost the server CPU, and Caddy has no rate limit of its own. Set up `fail2ban` (or an equivalent rate limit) as in 5.9; it is a recommended step, not an option. Careful when you write the filter: normal use produces many harmless 401s (the first request of every visit, before the browser asks for the password; the manifest; an uptime pinger), and the restaurant staff share one network address, so count only 401s that carried an `Authorization` header (Caddy's JSON log shows the header as `REDACTED`), use a high `maxretry`, and whitelist your own and the pinger's addresses. Caddy writes no access log until you add a `log` directive to the Caddyfile. Share the password with viewers by a channel other than this repo.

### 5.7 The Caddyfile

```bash
sudo cp ~/food-orders-src/Caddyfile /etc/caddy/Caddyfile
sudoedit /etc/caddy/Caddyfile      # replace customer.example.com and restaurant.example.com with your hostnames
```

The file also holds the **customer allow-list**: the customer host forwards only the routes the customer app calls (`GET /menu`, `/toppings`, `/payment-info`, `/my-orders`, `/my-orders/stream`, `/images/<name>`, `/orders/<id>/payment-qr`, and `POST /orders`, `/orders/<id>/switch-to-cash`, `/orders/<id>/renew-payment`); every other `/api/` path answers **404 from Caddy** there (the staff routes, `GET /orders` and the staff stream work on the restaurant host only). The list is kept in step by hand with the customer app and the API table in `CLAUDE.md`; a new customer route needs a Caddyfile change too. It also holds the cross-site guard: inside each site's `/api/*` block, a request whose `Sec-Fetch-Site` header is `cross-site` gets **403** (see section 11), the gate password is not forwarded to the backend (`header_up -Authorization`; the `X-Staff-*` headers still pass, including the staff login's `X-Staff-Session`: that is why the session token is its own header and not an `Authorization: Bearer` one, see `docs/staff-session-header-decision.md`), and pages cannot be framed (`X-Frame-Options`). Leave everything else, in particular the `/api/*` block, `request_body { max_size 64KB }`, `flush_interval -1` and automatic HTTPS (never add `auto_https off`). The `root` paths already match section 5.3. Check and start:

```bash
sudo systemctl restart caddy
systemctl is-active caddy
sudo journalctl -u caddy -n 30 --no-pager
```

You can also run `caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile`, but it reads the environment values from your own shell, not from the service, so it may report the missing hash even though the service has it. Trust the journal and the checks in section 8 instead.

Certificates are requested automatically on the first request once DNS points at the VM (section 6).

### 5.8 Install and start the backend service

```bash
sudo cp ~/food-orders-src/food-orders-backend.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now food-orders-backend
systemctl status food-orders-backend --no-pager
sudo journalctl -u food-orders-backend -n 30 --no-pager
curl -s http://127.0.0.1:3000/menu | head -c 300
ss -ltnp | grep 3000          # must show 127.0.0.1:3000, never 0.0.0.0 or [::]
```

Expect the log to say `staff routes: enabled` and the menu JSON to start printing. A brand-new database is created with the starting menu. Then run `systemd-analyze security food-orders-backend` and read what it flags. Further hardening ideas to try, all unverified: `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX`, `SystemCallFilter=@system-service`, `ProtectProc=invisible`, and `MemoryDenyWriteExecute=true` (Dart's AOT runtime may need an exception for that one). If a hardening option breaks the built bundle, the journal says why; this has **not** been tried on a real server.

Copy photos in (they need to be owned by the service user; see `CLAUDE.md` "Adding a picture" for names and sizes):

```bash
# On your laptop:
rsync -av -e "ssh -i ~/.ssh/food_orders_vm" ./photos/ SSH_USER@SERVER_IP:~/photos/
# On the VM:
sudo cp ~/photos/xoi-thit.webp /var/lib/food-orders/images/
sudo chown food-orders:food-orders /var/lib/food-orders/images/xoi-thit.webp
sudo -u food-orders sqlite3 /var/lib/food-orders/orders.db "UPDATE menu_items SET image = 'xoi-thit.webp' WHERE id = 'xoi-thit'"
```

Install the backup script now, so the first-install flow is complete (the schedule and the restore are explained in section 9):

```bash
sudo install -m 755 -o root -g root ~/food-orders-src/backup.sh /opt/food-orders/backup.sh
cd / && sudo -u food-orders /opt/food-orders/backup.sh
sudo ls -l /var/lib/food-orders/backups
```

Other menu edits work the same way (`CLAUDE.md` "Editing the menu"): prefix the `sqlite3` command with `sudo -u food-orders` and the path `/var/lib/food-orders/orders.db`. Take a backup before bigger edits.

### 5.9 Slow down password guessing (recommended)

Caddy checks the shared password with bcrypt, which is deliberately slow, so a bot trying many passwords costs the VM CPU and Caddy does not limit it. Install `fail2ban` and add a jail that bans addresses with repeated 401 answers in Caddy's log (needs the log turned on in the Caddyfile; the exact jail depends on your log setup, so follow fail2ban's documentation and test the ban), or use an equivalent rate limit in front of the VM. This is **unverified** here. Together with a long random gate password it is the real protection against guessing.

---

## 6. Domain and DNS (HOST2: owner decides)

You need a domain you control (bought from any registrar; the cost and rules are the registrar's, not covered here). At your DNS provider create two **A records** pointing at the VM:

| Name | Type | Value |
|---|---|---|
| `customer` (customer.example.com) | A | `SERVER_IP` |
| `restaurant` (restaurant.example.com) | A | `SERVER_IP` |

Add AAAA records only if the VM has a working public IPv6 address and the firewall allows it; otherwise skip them. Check from your laptop:

```bash
dig +short customer.example.com
dig +short restaurant.example.com
```

Both must print `SERVER_IP` before Caddy can get certificates (DNS changes may take minutes to hours). Caddy then fetches and renews certificates itself; ports 80 and 443 must stay reachable. Do not request certificates over and over while DNS is wrong: the certificate authority rate-limits failed attempts. If you ever change the VM's IP, update both records.

---

## 7. Release procedure

A release is the two web builds plus (only when the backend changed) a new backend bundle. Build the web apps and the backend from the **same revision**, because they share one API contract (`CLAUDE.md` "Backend").

### 7.1 Web apps (every release)

```bash
# On your laptop, project root:
export PATH="$HOME/development/flutter/bin:$PATH"
make check                      # optional but recommended
deploy/build.sh                 # writes build/customer and build/restaurant
test -f build/customer/index.html && test -f build/restaurant/index.html && \
rsync -a --delete --chmod=D755,F644 -e "ssh -i ~/.ssh/food_orders_vm" build/customer/   SSH_USER@SERVER_IP:/var/www/food-orders/customer/ && \
rsync -a --delete --chmod=D755,F644 -e "ssh -i ~/.ssh/food_orders_vm" build/restaurant/ SSH_USER@SERVER_IP:/var/www/food-orders/restaurant/
# (chained with && so a missing index.html stops the copy: --delete would otherwise wipe the live site)
```

If either `ls` fails, stop: syncing an empty build with `--delete` would wipe the live site. Mind the trailing `/` on both sides of each line: it means "the contents of this folder". `--delete` removes files on the server that are not in the build, so the target paths must be exactly the two web folders and nothing else.

Static files are read from disk on each request, so a **Caddy reload is not needed** for a web-only release. Reload only after changing the Caddyfile: `sudo systemctl reload caddy` (use `restart` if you changed the gate environment file). **For the public customer site release, the Caddyfile goes last, after the checks in 7.3.**

The first visit after a release may still show the old version for a returning visitor (see the stale `index.html` risk in section 11); tell staff to hard-reload (Ctrl+Shift+R, or close and reopen the tab).

### 7.2 Backend update (only when `backend/` changed)

A schema step runs automatically when the new backend starts, and **cannot be undone**, so take a backup first (`CLAUDE.md` "Storage").

**Steps 9 to 13 run together on the first start** of a backend that hasn't seen them (9: `delivered` becomes `finished`, `ready` becomes `preparing`; 10: the QR-image payment method; 11: the staff sessions table; 12: the order status log; 13: the customer order key column). On a database that already has steps 9 to 12, step 13 runs alone. Step 13 only adds a column and an index; every order placed before it has no key, so only staff can act on it (the customer can't pay or switch it from the phone). So: dated backup first (step 1 below), taken when no orders are coming in (or stop the service first: `sudo systemctl stop food-orders-backend`), so no order placed after the backup is lost if you have to restore it; and for this release do **7.2 first and the 7.1 web upload only after** the new backend is running (Caddy serves new web files at once, and the new apps don't work against the old backend); then tell staff to hard-reload. A tab opened before doesn't know the new statuses and its staff actions get 400 or 401 until it is reloaded and signed in. Test the upgrade once on a copy of the real `orders.db` first, with the **new** version's `backend/` (the rehearsal in 9.4). No new environment variable is required (`STATIC_QR_IMAGE`, 5.5, is optional; `TRUSTED_PROXIES` is not needed on systemd, see 5.5). Every backend restart signs all staff out (sessions are deleted at each start), so staff sign in again after the update.

```bash
# 1. On the VM: backup first
cd / && sudo -u food-orders /opt/food-orders/backup.sh

# 2. On your laptop: send the new source (same rsync as 5.4)
# 3. On the VM: build next to the running one (the service keeps running)
cd ~/food-orders-src/backend
dart pub get
dart build cli -t bin/server.dart -o "$HOME/food-orders-build"
# 4. Check the NEW bundle is complete BEFORE touching the running one. If the
#    build refused because the folder exists, remove that one folder
#    (rm -r ~/food-orders-build, typed out) and build again.
ls "$HOME/food-orders-build/bundle/bin/server" "$HOME/food-orders-build/bundle/lib"
# 5. Only now keep the previous (good) bundle for a rollback, then swap
sudo rsync -a --delete /opt/food-orders/bundle/ /opt/food-orders/bundle.prev/
sudo systemctl stop food-orders-backend
sudo rsync -a --delete "$HOME/food-orders-build/bundle/" /opt/food-orders/bundle/
sudo chown -R root:root /opt/food-orders
sudo chmod -R go+rX /opt/food-orders
sudo systemctl start food-orders-backend
sudo journalctl -u food-orders-backend -n 30 --no-pager
curl -s http://127.0.0.1:3000/menu | head -c 200
```

(`backup.sh` is installed in 5.8. If a backend update fails on the swap and you already ran step 5 once, do not run step 5 a second time: it would overwrite `bundle.prev` with the bad bundle.)

**Rollback:** stop the service, `sudo rsync -a --delete /opt/food-orders/bundle.prev/ /opt/food-orders/bundle/`, start it. **This restores the previous program only, not the database.** If the new version already ran a schema step, the older program may not understand the database; restore the backup taken in step 1 (section 9.5).

### 7.3 The public customer site: release order (read before the first release that opens the customer host)

The new Caddyfile **removes the website password from the customer host** and puts the allow-list in front of the backend. Deployed **alone**, or before the new backend, it would open `POST /orders` to the whole internet against an old backend that trusts client prices, has no order keys and no rate limit. So the order is fixed, and the Caddyfile is **last**:

1. **Dated backup** (7.2 step 1), taken when no orders are coming in.
2. **The new backend** (7.2): schema step 13 runs. `sudo journalctl -u food-orders-backend -n 30 --no-pager` must show the backend started, `staff routes: enabled` and `trusted proxies: 2`. Staff must be able to sign in, so `STAFF_ID` and `STAFF_PASSWORD` must be valid (without them every order list stays empty behind the login screen).
3. **Both web builds** (7.1), from the same revision as the backend. Staff reload every restaurant tablet (Ctrl+Shift+R) and sign in again.
4. **Check with the old Caddyfile still live**, so the customer site is still behind the password: sign in to the restaurant site (the order list appears), then on a phone open the customer site (password), place a cash order and see it in the banner; it appears on the restaurant screen; the restaurant status change works.
5. **Only then** copy the new Caddyfile, check it, and reload: `sudo cp ~/food-orders-src/Caddyfile /etc/caddy/Caddyfile`, edit the hostnames again (5.7), check it with `caddy validate --config /etc/caddy/Caddyfile` (run it with the two `FOOD_ORDERS_AUTH_*` values in its environment, otherwise it complains about the empty hash; **nobody has run this on the shipped file, so it is your first real check**), then `sudo systemctl reload caddy`, `sudo journalctl -u caddy -n 30 --no-pager`. Run the checks in 8 (the customer part of the list).

**Rolling the Caddyfile back** means putting `import demo_gate` back under the customer site's line and reloading Caddy. **Never roll the backend back while the customer host has no password.** An old backend reopens `GET /orders` and the stream, drops the key check and trusts client prices again: put the gate back first, and then roll back **all four together**: the old backend program, the dated backup of the data, and both old web builds.

**One file, two hosts:** if the restaurant gate values are unset, Caddy refuses to load the file (5.6), and that **also stops the public customer host**. Check `FOOD_ORDERS_AUTH_USER` and `FOOD_ORDERS_AUTH_HASH` before every Caddy restart.

---

## 8. Checks after setup (owner acceptance)

All of these are **unverified until you do them**:

1. From your laptop: `curl -sI https://customer.example.com/` returns **200** with no password (the customer host is public). `curl -sI https://restaurant.example.com/` returns **401** without a login, and **200** with it (`curl -sI -u demo https://restaurant.example.com/`, which prompts for the password instead of putting it in the command).
2. `curl -sI http://customer.example.com/` redirects to `https://` (Caddy's default).
3. On the VM: `ss -ltnp | grep 3000` shows `127.0.0.1:3000` only. **Port 3000 is closed from outside.** From a different network (for example a phone on mobile data, or any other machine): `curl -m 5 http://SERVER_IP:3000/menu` must fail or time out. If it answers, stop and fix the firewall before anything else.
   An external uptime pinger must **not** get the shared password: point it at the customer host (200), or count the restaurant host's `401` as up, because it already proves Caddy is up.
4. On a phone **on mobile data (not your home wifi)**: open `https://customer.example.com` (no password), place an order. It shows up live on `https://restaurant.example.com` (open on another device or tab, signed in with the website password and then the staff login). Browser behaviour with basic auth on the restaurant site is unverified: the live stream should reuse the page's credentials, and the service worker and manifest requests may behave differently (section 11).
5. Orders survive `sudo systemctl restart food-orders-backend` and a full `sudo reboot` of the VM (the backend and Caddy are enabled, so they come back by themselves).
6. A staff login works in the restaurant app (the staff ID and password from 5.5, separate from the shared website password). Without a staff session the restaurant app shows no orders at all.
7. A photo copied to the images folder shows on the menu over HTTPS.
8. A backup is created and a restore rehearsed (section 9).

**After the release with schema steps 9 to 12** (the statuses "Đã phục vụ" and "Đã thanh toán", the staff login, the payment QR picture), also check:

9. The database reached the newest version: `cd / && sudo -u food-orders sqlite3 -readonly /var/lib/food-orders/orders.db "PRAGMA user_version"` prints `15` (`14` for a release before the translated menu names). A lower number means the new backend isn't the one running (a failed step stops the backend, it never keeps running half-upgraded): check `sudo systemctl status food-orders-backend` and `sudo journalctl -u food-orders-backend -n 50 --no-pager`, and keep the backup from 7.2 step 1.
10. If `STATIC_QR_IMAGE` is set (5.5): `sudo journalctl -u food-orders-backend -b --no-pager | grep -F 'static QR transfer'` shows `static QR transfer: enabled` (the last line counts; it is printed once per start, so a short `-n 30` tail can miss it).
11. One "Chuyển khoản" order end to end, on a phone: the cart offers "Chuyển khoản" (not greyed out); the payment page shows your QR picture and the amount. On the restaurant site, signed in, the order shows "Chưa thanh toán"; "Đã nhận chuyển khoản" asks "Vui lòng kiểm tra nếu đơn hàng đã được thanh toán" and then shows "Đã thanh toán"; "Đánh dấu đã phục vụ" asks the same question (and that it changes the month's report), then gives "Đã phục vụ". **Then cancel the test order** ("Đổi trạng thái" → "Đã hủy"): a "Đã phục vụ" order counts as income in that month's Excel reports. Scanning the QR with your banking app is yours to check (agents can't scan).
12. Signed in on the restaurant site: a status change ("Đổi trạng thái") and a price or sold-out change work with no password prompt; the month export ("Xuất đơn hàng theo tháng") asks for the staff ID and password.
13. After `sudo systemctl restart food-orders-backend`, the next staff tap shows the login screen ("Phiên đăng nhập đã hết, vui lòng đăng nhập lại"): every restart signs staff out. Sign in again.

**After the public customer site release (schema step 13, the new Caddyfile).** All unverified until you do them; none of them can be run by an agent:

14. The database reached version 13 (as in check 9, the number is `13`), and the startup line `trusted proxies: 2` is there (systemd).
15. The staff routes are **404 on the customer host** (Caddy answers, the backend is never reached): `curl -s -o /dev/null -w '%{http_code}\n' -X POST https://customer.example.com/api/staff/login`, and the same for `GET https://customer.example.com/api/orders`, `GET .../api/orders/stream` and `-X PATCH .../api/orders/x`. Each prints `404`. A customer route such as `GET https://customer.example.com/api/menu` is `200`.
16. A cross-site POST is refused on both hosts: `curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'Sec-Fetch-Site: cross-site' https://customer.example.com/api/orders` prints `403`. On the restaurant host send the website password too (`-u demo`, it asks for it), otherwise the `401` comes first. (This guard stops only `Sec-Fetch-Site: cross-site`: see the limits in section 11.)
17. `curl -sI http://customer.example.com/` redirects with `308` to `https://`. A request to the server's address with an unknown `Host` header (`curl -sI -H 'Host: other.example' https://SERVER_IP/ -k`) serves nothing from your sites.
18. A customer route on the restaurant host without the website password is `401` (`curl -s -o /dev/null -w '%{http_code}\n' https://restaurant.example.com/api/menu`).
19. **The client address really arrives (two real addresses).** **Do this when the shop is closed and staff know:** the 21 cash orders ring the chime on the kitchen screen, they use 21 of the 60 orders per 10 minutes that the whole shop shares (cancelling does not give them back), and real customers can get "Too many orders" for those 10 minutes. Place one order from your home wifi and one from a phone on mobile data, then check that the backend sees them as **different** clients. The backend never logs an address, so the check is by effect: from one of them, place 21 orders in 10 minutes; the 21st gets "Too many orders" (cancel the test orders afterwards in the restaurant app: they are real cash orders), and the other connection can still order at the same moment. If **both** are refused together, every customer shares one bucket: `TRUSTED_PROXIES` doesn't match the proxy's address (section 5.5 or 11a.3), or Docker's userland proxy hides the real address (see 11a.10).

---

## 9. Backups and restore (HOST5)

`deploy/backup.sh` writes a matching pair per run into `/var/lib/food-orders/backups/`: `orders-DATE.db` (made with `sqlite3 .backup`, safe while the server runs) and `images-DATE.tar.gz`, keeping the last 14 pairs. The files are mode 600 and hold customer names: do not email them or commit them.

### 9.1 Install and run once

The script is installed and run once in 5.8 (first install). Run it again any time with:

```bash
cd / && sudo -u food-orders /opt/food-orders/backup.sh
sudo ls -l /var/lib/food-orders/backups
```

### 9.2 Schedule it (daily)

Use root's crontab so the job runs as the service user without a login shell:

```bash
sudo crontab -e
```

Add this line (daily at 03:17 server time):

```
17 3 * * * cd / && runuser -u food-orders -- /opt/food-orders/backup.sh 2>&1 | logger -t food-orders-backup
```

Check the next day with `sudo journalctl -t food-orders-backup -n 20 --no-pager` and `sudo ls -l /var/lib/food-orders/backups`. **Unverified until you see the files appear.**

### 9.3 Copy backups off the VM

Backups on the same disk do not survive losing the VM. Pull them to your laptop now and then (the folder is owner-only, so the remote `rsync` runs with `sudo`; the default login on the Ubuntu cloud images has that right):

```bash
# On your laptop:
mkdir -p ~/food-orders-backups
rsync -av --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" SSH_USER@SERVER_IP:/var/lib/food-orders/backups/ ~/food-orders-backups/
```

Keep them somewhere private; they contain customer names. A compromised backend runs as the service user and could change or delete its own backups on the same disk, so an offsite copy (this pull) is the one that counts.

### 9.4 Restore rehearsal (does not touch live data)

Do this once soon after setup, and again after big changes. It only **reads** a backup:

```bash
# On the VM. Replace the date part with a real file name from the folder.
cd / && sudo -u food-orders sqlite3 -readonly /var/lib/food-orders/backups/orders-2026-11-22-031700.db "PRAGMA integrity_check; PRAGMA user_version; SELECT count(*) FROM orders;"
sudo tar -tzf /var/lib/food-orders/backups/images-2026-11-22-031700.tar.gz | head
```

Expect `ok`, the schema version, your order count, and the picture names. For a fuller rehearsal, pull a backup to your laptop (9.3) and start the backend against it with `ORDERS_DB=/path/to/copy.db dart run bin/server.dart` from `backend/`.

### 9.5 Real restore (only when you need it)

```bash
sudo systemctl stop food-orders-backend
sudo cp -p /var/lib/food-orders/orders.db /var/lib/food-orders/orders.before-restore.db
sudo install -m 600 -o food-orders -g food-orders /var/lib/food-orders/backups/orders-2026-11-22-031700.db /var/lib/food-orders/orders.db
sudo rm -f /var/lib/food-orders/orders.db-wal /var/lib/food-orders/orders.db-shm /var/lib/food-orders/orders.db-journal
cd / && sudo -u food-orders tar -xzf /var/lib/food-orders/backups/images-2026-11-22-031700.tar.gz -C /var/lib/food-orders --no-same-owner
sudo chown food-orders:food-orders /var/lib/food-orders/orders.db
sudo chmod 700 /var/lib/food-orders /var/lib/food-orders/images
sudo systemctl start food-orders-backend
```

The `cp -p` line errors harmlessly if there is no database yet. Use the matching pair (same timestamp). The `rm -f` line names three leftover side files of the old database, which must not sit next to the restored one. If the backup is from an older schema, the backend upgrades it on start.

---

## 10. Keep-alive (Oracle) and a lost VM

**Oracle idle reclamation (second-hand, confirm on Oracle's current Always Free terms):** instances that look idle for a long time may be stopped or reclaimed. Mitigation: the backend and Caddy are always running, so real use counts; check the console now and then, and read the page for the current thresholds. Upgrading the account to pay-as-you-go while staying inside the free resources is reported to avoid reclamation, but confirm that with Oracle and mind the billing risk. Do not run fake busy-work loops without reading the terms. A tiny external uptime pinger does not count as CPU activity but does tell you when the VM is down. Google's e2-micro has no such rule (second-hand).

**If the VM is lost** (deleted, reclaimed, broken): rebuild from this guide.
1. Create a new VM (section 3) and follow sections 4 and 5. Keep the password for the shared gate and the staff ID and password in your password manager: `backend.env` and `food-orders-auth.env` are not in any backup and must be recreated.
2. Update the two A records to the new `SERVER_IP` (section 6).
3. Copy the latest backups from your laptop back to the VM, then do the real restore (9.5; the first run of the backend creates the empty folders and database, so stop it before restoring):

   ```bash
   # On your laptop:
   rsync -av -e "ssh -i ~/.ssh/food_orders_vm" ~/food-orders-backups/ SSH_USER@SERVER_IP:~/restore/
   # On the VM:
   sudo systemctl stop food-orders-backend
   sudo install -d -o food-orders -g food-orders -m 700 /var/lib/food-orders/backups
   sudo install -m 600 -o food-orders -g food-orders ~/restore/orders-DATE.db ~/restore/images-DATE.tar.gz /var/lib/food-orders/backups/
   ```

   Then run the commands of 9.5 with those two file names. `cp -p orders.db` there errors harmlessly if no database exists yet.
4. Run a web release (7.1). Re-check section 8.

Backups you never copied off the VM are lost with it; this is why 9.3 matters.

---

## 11. Known risks and weak points (stated plainly)

- **The customer site is public on the internet, with no password and no customer accounts** (PS-17). What protects it is the backend and Caddy, not a login: each order has a secret **customer key** that only the browser that placed it holds (the customer routes `switch-to-cash`, `renew-payment`, `payment-qr` and `GET /my-orders` need it, so the old risk "anyone who knows an order id can switch all unpaid orders to cash" is gone); `GET /orders` and the live order stream need a **staff session** (customer names are no longer open to anyone who passes a gate); the server takes **prices and names from the menu** (a client can't set its own price); `POST /orders` is **rate-limited** per client address and in total, and unpaid "Chuyển khoản" orders are capped; the Caddy **allow-list** forwards only the customer routes there. What remains: whoever holds a customer key (for example a shared phone, or a script injected into the customer page: the key sits in `localStorage` and no `Content-Security-Policy` is set) can act on that customer's orders; anyone can place fake cash orders within the limits, and about 3 addresses can hold the whole ceiling of 60 orders per 10 minutes so real customers get "Too many orders" (`CLAUDE.md` "Known limitations"). The order id is still chosen by the client.
- **The restaurant site still relies on one shared website password plus one shared staff login** (PS-18): the website password (HOST3) is shared by everyone who knows it, and the staff login is one account with sessions, not per-person accounts. Real accounts are a later decision.
- **Per-client limits are only as good as the client address.** The limits (20 orders per 10 minutes per address, 5 unpaid "Chuyển khoản" orders per address, 32 open streams per address) are held in memory, so a backend restart clears them. Everyone on one network (the shop's own wifi, a carrier NAT) shares one bucket, so about 20 attempts from anyone there can block ordering for all of them for up to 10 minutes. If `TRUSTED_PROXIES` doesn't match the real proxy address (5.5 for systemd, 11a.3 for Docker), **every** customer shares one bucket. A request whose peer address is unknown lands in one shared bucket too. Whether the real address arrives for IPv6 and cellular customers in Docker is **unverified** (11a.7 item 9).
- **A customer who clears the browser storage, uses a private window or changes phone loses sight of their orders** (there is no recovery route; they ask staff). Orders placed before schema step 13 have no key, so only staff can pay or switch them. A lost `POST /orders` reply (the network drops after the server stored the order) also loses the key: the customer never sees that order and a retry with the same id gets 409, so they ask staff.
- **Caddy has no read-header timeout in 2.6.2**, so a slow-connection attack now works against the public customer host. A `servers { timeouts }` block would be a new Caddyfile directive and is its own task, not done here. Not tested against a real attack.
- **Only `POST /orders` is rate-limited.** The public GET routes (`/menu`, `/toppings`, `/payment-info`, `/images`, `/my-orders`) and the per-order routes (`renew-payment`, `switch-to-cash`, `payment-qr`) have no per-client limit of their own, and neither has Caddy. The per-order routes are protected only by the 256-bit order key, so guessing one is infeasible, but anyone can generate load, and the stream caps do not cover repeated polling of `GET /my-orders`.
- **Free tiers can change or be withdrawn.** Prices, limits and regions here are second-hand and dated 2026-11-09. Re-check the official pages periodically.
- **Single VM, no redundancy.** One machine, one disk. If it dies you are down until you rebuild (section 10). Backups are daily at best; orders since the last backup are lost.
- **Plain updates by hand.** Security updates for Ubuntu are automatic by default; Caddy, the Dart SDK and the backend's packages are not. Update them on purpose.

Open follow-ups from the reviews of the Caddy config (P2, not blockers for a demo; to do later):
- **No HSTS yet.** Caddy's `http` to `https` redirect happens before the password check, so the password is never sent over plain `http`, and browsers cache the credentials per origin (scheme included). The real risk is an attacker on the same network stripping the TLS upgrade (SSL-strip) or showing a fake login page on the first visit. Tell viewers to type or bookmark `https://` only, and once certificates work add `header Strict-Transport-Security "max-age=31536000"` to both site blocks.
- **No rate limit in Caddy, bcrypt cost 14 (restaurant host).** Each wrong password costs the server about a second of CPU, so guessing can also slow the VM down. A long random gate password plus `fail2ban` or an equivalent rate limit (5.9) is a recommended step.
- **`@nocache` does not cover `/` or deep links.** The no-cache header applies to `/index.html` and `/flutter_service_worker.js` only, so a returning visitor may see an old `index.html` after a deploy. A hard reload fixes it.
- **Manifest and service worker behind basic auth.** The browser may fetch `manifest.json` without credentials and get 401 (the `crossorigin` attribute in `web/index.html`). Harmless for the app itself, may only affect "install as app". Unverified.
- **Cross-site requests with saved credentials (fixed in the Caddyfile; the guard has limits).** After a staff member logs in to the restaurant site, their browser keeps the gate credentials, and the backend does not check `Content-Type`. A hostile web page could therefore send a "simple" cross-site `POST` (type `text/plain`, no-cors) to `https://<host>/api/orders` with those credentials attached, and so get past the gate. On the customer host there are no credentials to attach, but the same page could still post orders from a visitor's browser. `deploy/Caddyfile` now answers any `/api/*` request with `Sec-Fetch-Site: cross-site` with **403** before it reaches the backend, and does not forward the `Authorization` header. Tested locally on Caddy 2.6.2 with a stand-in backend, on the file as it was **before** the customer allow-list and the removal of the customer password (cross-site 403, same-origin and no-header requests pass); the current files have not been run through Caddy by anyone, and none of it was tested with a real browser. Limits: it relies on browsers sending `Sec-Fetch-Site` (current Chrome, Firefox and Safari 16.4 or newer do; an older browser, for example an iPhone that can no longer update past Safari 16.3, sends none and is NOT protected, so do not share the URL with viewers on such devices), and it does not stop a hostile page on a sibling site such as `restaurant.` calling `customer.` as `same-site`; the apps only call their own origin, so refusing `same-site` as well would be a later hardening step. **On the customer host a browser that sends no `Sec-Fetch-Site` header (for example Safari before 16.4) is not stopped:** a hostile page can still post cash orders from such a visitor's browser. It only uses up that visitor's own order limit, and no credentials are involved. A backend `Content-Type` check remains an optional second layer.
- **A stale password makes the restaurant stream reconnect noisily** (every 2 s, harmless). The customer app, when its stream is refused (503 or 400), polls `GET /my-orders` every 15 to 30 seconds instead of retrying.
- **Backup files are mode 600 but unencrypted** and sit on the same disk until you copy them off.
- **Gate scope:** the website password covers the restaurant host only (everything it serves, `/api/*` included). The cross-site guard covers `/api/*` only on both hosts; the static pages hold no data. Responses also carry `X-Frame-Options: DENY` and `frame-ancestors 'none'` (no framing); whether the Flutter service worker or any browser behaves oddly with these is unverified.
- **Not verified on a real server:** every command here, the systemd hardening against the built bundle, ARM versus x86 builds, Oracle's iptables behaviour, and browser behaviour behind the gate.
- Old problem now fixed, for the record: an earlier `deploy/Caddyfile` rewrote every `/api/*` request to `/index.html`; the `handle` blocks in the current file prevent that.

---

## 11a. Running with Docker (alternative to sections 5 to 7)

**Nothing in this section has been run.** No agent ran Docker, `sudo`, or any command below; the files in `deploy/docker/` and `backend/Dockerfile` were written and reviewed, never built or started. Every step is "unverified until you do it" (section 12). The decisions behind it (DOCKER1 to DOCKER10) are in `docs/ci-cd-decisions.md`.

Placeholders are the same as at the top of this guide (`customer.example.com`, `restaurant.example.com`, `SERVER_IP`, `SSH_USER`). Never paste a real password, hash or key into the repo.

### 11a.1 Docker or systemd: pick one

Docker here is an **alternative** to sections 5.1 to 5.8 and 7.2, not a replacement (DOCKER1). The systemd path and its cards stay valid.

| | systemd path (sections 5 to 7) | Docker path (this section) |
|---|---|---|
| Caddy | apt package, runs as a service | stock image `caddy:2.6.2` in a container |
| Backend | built on the VM with `dart build cli`, run by systemd | image built on the VM from `backend/Dockerfile`, run by Compose |
| Needs on the VM | Caddy and the Dart SDK | Docker Engine only |
| Data folder | `/var/lib/food-orders/` (user `food-orders`) | `/var/lib/food-orders/data/` (uid 10001) |
| Secrets | `/etc/food-orders/backend.env`, `/etc/caddy/food-orders-auth.env` (restaurant gate) | `/etc/food-orders/backend.env`, `/etc/food-orders/caddy.env` |

Both paths want ports **80 and 443**, so run only one of them on a machine. If you switch, stop and disable the other first (`sudo systemctl disable --now caddy food-orders-backend` for the systemd path) and copy the database and pictures across by hand after a backup. Sections 1 to 4, 6 (DNS), 8 (checks) and 11 apply to both; of section 10 only the lost-VM recipe carries over (the keep-alive paragraph is Oracle-only).

The Docker files:

```
backend/Dockerfile                  the backend image (build: dart:3.14.0, run: debian:bookworm-slim, user uid 10001)
backend/.dockerignore               keeps backend/data/ and secrets out of the build
deploy/docker/compose.yaml          the stack: backend, caddy, and the one-shot backup (profile "tools")
deploy/docker/Caddyfile             same rules as deploy/Caddyfile, hostnames from the environment, upstream backend:3000
deploy/docker/backup.Dockerfile     the backup image (runs deploy/backup.sh unchanged)
deploy/docker/backend.env.example   names and fake values for /etc/food-orders/backend.env
deploy/docker/caddy.env.example     names and fake values for /etc/food-orders/caddy.env
.dockerignore                       the backup build may only see deploy/backup.sh
```

`deploy/docker/Caddyfile` is kept in sync **by hand** with `deploy/Caddyfile`. If you change the gate, the customer allow-list, the cross-site guard or the body limit in one, change the other.

### 11a.2 Install Docker Engine (DOCKER8: your job, official repository)

On the VM, follow Docker's **official** page for your Ubuntu version ("Install Docker Engine on Ubuntu", https://docs.docker.com/engine/install/ubuntu/), the "Install using the apt repository" method. Check the repository's signing-key fingerprint against the one on that page, and never pipe a downloaded script into a shell (`curl ... | sh`). You need the Engine and the **Compose v2 plugin** (`docker compose`, with a space). Then:

```bash
sudo docker version
sudo docker compose version
```

Do not add your login to the `docker` group: anyone in it is root-equivalent. This guide runs every Docker command with `sudo`.

**Warning: Docker bypasses `ufw`.** A port that a container publishes is opened by Docker's own firewall rules, which are evaluated before `ufw`'s. So `sudo ufw status` showing only 22, 80 and 443 does **not** prove that port 3000 is closed. The protection is that the compose file never publishes it (11a.4), and the check is a request from another machine (11a.7). Only **80 and 443** may ever be published. Never run `docker run -P`, `-p 3000:3000`, or `network_mode: host` for the backend. (Whether Docker's rules and Oracle's built-in `iptables` rules (3.1) interact badly is unverified; read the iptables note in 3.1 first.)

### 11a.3 Folders, ownership and the two env files (on the VM)

The backend container runs as uid **10001** and `compose.yaml` mounts the host folders below. A missing folder is an error on purpose (`create_host_path: false`), so create them first:

```bash
sudo mkdir -p /var/lib/food-orders/data/images /var/lib/food-orders/backups /etc/food-orders
sudo chown -R 10001:10001 /var/lib/food-orders/data
sudo chown 10001:10001 /var/lib/food-orders/backups
sudo chmod 700 /var/lib/food-orders/data /var/lib/food-orders/backups
sudo mkdir -p /var/www/food-orders/customer /var/www/food-orders/restaurant
sudo chown -R "$USER":"$USER" /var/www/food-orders
sudo mkdir -p /opt/food-orders-src
```

Consequence: the data and backups folders belong to uid 10001 and are mode 700, so **you** cannot read them without `sudo`. Copying a picture needs `sudo cp`, and `sqlite3` on the database runs as `sudo -u '#10001'` (11a.9). Those are your commands on the VM; this guide's examples show them, an agent never runs them.

**`/etc/food-orders/backend.env`** (mode 600, owned by root: Compose reads it as root, unlike the systemd path where `food-orders` owns it). Create it empty first, then edit (**only the first time**: `install` from `/dev/null` overwrites an existing file with an empty one, so if the file already exists use `sudoedit` alone):

```bash
sudo install -m 600 -o root -g root /dev/null /etc/food-orders/backend.env
sudoedit /etc/food-orders/backend.env
```

Variable **names** (copy the layout from `deploy/docker/backend.env.example`; the rules for each value are in 5.5 and `CLAUDE.md` "Staff ID and password" and "Shop and bank settings"):

```
STAFF_ID=
STAFF_PASSWORD=
# optional: SHOP_NAME, SHOP_TAX_CODE, SHOP_ADDRESS, SHOP_LOCATION, SHOP_REPRESENTATIVE
# optional: BANK_BIN, BANK_ACCOUNT, BANK_ACCOUNT_NAME, BANK_NAME
# optional: STATIC_QR_IMAGE   (the payment QR picture's file name, 11a.11)
TRUSTED_PROXIES=172.30.0.10
```

- The example file ships `STAFF_PASSWORD=CHANGE-ME`, which is deliberately too short: if you forget to replace it, the staff routes stay off (403) instead of running with a published password.
- **Avoid `$` and ` #` (a space then a hash) in the values.** Compose reads `$` as a variable and ` #` as a comment. `openssl rand -hex 12` output is safe. If a value needs a `$`, wrap it in single quotes.
- **`TRUSTED_PROXIES=172.30.0.10` stays in the file, and must equal the Caddy container's fixed address.** The backend counts orders per client address and believes the `X-Forwarded-For` header only from the proxies listed here. In Docker, Caddy reaches the backend from its own container address, which `deploy/docker/compose.yaml` fixes as `ipv4_address: 172.30.0.10` (subnet `172.30.0.0/24`). If you change the subnet or that address because it collides with a network on your host, change **all three together**: the subnet, the caddy `ipv4_address`, and this line. If they drift apart the backend ignores the header, prints `X-Forwarded-For from an untrusted peer ignored; check TRUSTED_PROXIES` once, and **every customer shares one limit** (20 orders per 10 minutes for all of them together). The value is **one plain IP address, or a comma-separated list**: a range (`172.30.0.0/24`), an address with a port or a space inside is invalid; the backend then prints `TRUSTED_PROXIES is invalid, using the default` and falls back to `127.0.0.1,::1`, which does not match Docker. It is not a secret. Do **not** copy this value to a systemd `backend.env` (5.5).
- Do **not** set `BIND_ADDRESS`, `ORDERS_DB` or `IMAGES_DIR` here: the image sets them.
- `env_file` values are visible in `sudo docker inspect`, so keep the `docker` group empty or a very short list.

**`/etc/food-orders/caddy.env`** (mode 600, root). Variable names: `CUSTOMER_HOST`, `RESTAURANT_HOST`, `FOOD_ORDERS_AUTH_USER`, `FOOD_ORDERS_AUTH_HASH`. Make the hash with the same Caddy version the stack runs (it asks for the password at a prompt, twice; copy the line that starts with `$2a$`):

```bash
sudo docker run --rm -it caddy:2.6.2 caddy hash-password
# First time only: this empties an existing file. If caddy.env exists, use sudoedit alone.
sudo install -m 600 -o root -g root /dev/null /etc/food-orders/caddy.env
sudoedit /etc/food-orders/caddy.env
```

```
CUSTOMER_HOST=customer.example.com
RESTAURANT_HOST=restaurant.example.com
FOOD_ORDERS_AUTH_USER=demo
FOOD_ORDERS_AUTH_HASH='$2a$14$...the line you copied...'
```

**The `$` in the bcrypt hash:** the hash is wrapped in single quotes. The expectation is that single quotes keep `$` literal in Compose v2 `env_file` and that the file is passed with `env_file:` and never interpolated. This is **unverified** until you run `sudo docker compose -f deploy/docker/compose.yaml config --quiet` (no error; `--quiet` so no value is printed) and log in to the real site with the real password. If login fails with the right password, suspect this first. The gate password here is the shared website password (5.6); the staff password is a different one. Use a long random one (20 or more characters) and set up `fail2ban` or an equivalent as in 5.9 (the Caddy log reaches `docker logs`, not a file, so the jail needs adapting; unverified).

If both Caddy credentials are unset every request to the **restaurant** host gets 401; if only the hash is unset Caddy refuses to load the file and the public customer host stops too (one file). An unset hostname falls back to the local-only names `localhost` and `restaurant.localhost`, which never ask a public CA for a certificate.

### 11a.4 `BIND_ADDRESS` inside the container (the one exception)

The backend normally listens on `127.0.0.1` only, and section 2 and the unit file `deploy/food-orders-backend.service` say never to set `BIND_ADDRESS=0.0.0.0`. **For the systemd path that stays true.** In Docker the image sets `BIND_ADDRESS=0.0.0.0` (in `backend/Dockerfile`), because the Caddy container reaches the backend over the private Compose network and cannot reach a loopback-only server. That is safe **only** because the `backend` service in `compose.yaml` has **no `ports:` and no host networking**: nothing outside Docker can reach port 3000. The 64 KB body limit, the restaurant's shared password, the customer allow-list and the cross-site guard all live in Caddy, so a published port 3000 would skip all of them. **Never add `ports:` to the backend service**, never use `-p 3000:3000` or `docker run -P` on that image, and keep your own override files from doing it.

### 11a.5 First install

**On your laptop**, from the project root. Send the source (the same excludes as 5.4) and the first web builds. The trailing `/` rules of 7.1 apply; `--delete` only on these exact target folders:

```bash
ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP 'sudo mkdir -p /opt/food-orders-src'
rsync -a --delete --exclude data/ --exclude .dart_tool/ --exclude build/ \
  --chown=root:root --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" backend/ SSH_USER@SERVER_IP:/opt/food-orders-src/backend/
rsync -a --delete --chown=root:root --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" deploy/ SSH_USER@SERVER_IP:/opt/food-orders-src/deploy/
rsync -a --chown=root:root --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" .dockerignore SSH_USER@SERVER_IP:/opt/food-orders-src/.dockerignore

export PATH="$HOME/development/flutter/bin:$PATH"
deploy/build.sh
test -f build/customer/index.html && test -f build/restaurant/index.html && \
rsync -a --delete --chmod=D755,F644 -e "ssh -i ~/.ssh/food_orders_vm" build/customer/   SSH_USER@SERVER_IP:/var/www/food-orders/customer/ && \
rsync -a --delete --chmod=D755,F644 -e "ssh -i ~/.ssh/food_orders_vm" build/restaurant/ SSH_USER@SERVER_IP:/var/www/food-orders/restaurant/
```

**On the VM.** The source folder must stay owned by root (the cron job in 11a.8 builds from it as root):

```bash
sudo chown -R root:root /opt/food-orders-src
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml config --quiet     # checks the file and the env files; prints nothing when fine
sudo docker compose -f deploy/docker/compose.yaml build              # the backend image (the first build downloads a precompiled SQLite: needs network)
sudo docker compose -f deploy/docker/compose.yaml --profile tools build backup
sudo docker compose -f deploy/docker/compose.yaml up -d
sudo docker compose -f deploy/docker/compose.yaml ps
sudo docker compose -f deploy/docker/compose.yaml logs --tail 30 backend
```

Notes:
- **At the first real build, check two things in `backend/Dockerfile` and the backup image:** that the tag `dart:3.14.0` exists (it was never looked up), and which Debian release that Dart image is built on. If it is newer than `bookworm`, the bundle may fail with `GLIBC_x.y not found` in the run stage; then use the matching Debian there. The base images are **not pinned by digest yet** (DOCKER2): once the first build works, pin the digests you tested.
- `caddy:2.6.2` is a **November 2022** release. It is used because the Caddyfile uses `basicauth` (DOCKER5), and it is an **accepted risk**: it gets no fixes. **Revisit by 2027-03-01:** move to a current 2.x, and rename `basicauth` to `basic_auth` in **both** `deploy/Caddyfile` and `deploy/docker/Caddyfile` in the same change. The image is not pinned by digest either.
- The backend log should say `staff routes: enabled`. A request line for `GET /menu` appears every 30 seconds: that is the image's health check, not a visitor.
- `caddy` starts only after `backend` is healthy (up to about a minute on a fresh start).
- On a 1 GB machine the image build may run out of memory; add the swap file from 5.4 first.
- `compose.yaml` hardens the containers (`read_only`, `cap_drop: [ALL]`, `no-new-privileges`, memory limits, `init`). **Whether the Dart bundle, SQLite and Caddy 2.6.2 run under those options is unverified.** If a container will not start, `docker compose logs` says why; relax one option at a time in your server copy and tell the maintainer.
- **Never run `docker compose down -v`**: `-v` deletes the `caddy_data` volume (certificates and the ACME account), and the certificate authority rate-limits re-requests. Plain `down` is fine; your database is in a host folder, not a volume. To stop without removing: `docker compose ... stop`.

### 11a.6 Releases

**Web-only release (no restart).** Same as 7.1 (build, then the two guarded `rsync` lines to `/var/www/food-orders/...`). Caddy reads the files from read-only mounts of those folders on each request, so nothing is restarted. Tell staff to hard-reload (see 7.1). Unverified: that a mounted folder shows `rsync --delete` changes at once.

**Backend release (only when `backend/` changed).** A new schema step runs when the new backend starts and **cannot be undone**, so **run the backup first, before every backend update**. **Steps 9 to 13 run together on the first start** of a backend that hasn't seen them (as in 7.2; on a database with steps 9 to 12, step 13 runs alone): dated backup first, `up -d backend` **before** the new web builds go live (step 4 below) and before anyone reloads, and staff sign in again (every restart ends all staff sessions). Test the upgrade once first on a copy of the real `orders.db` with the **new** version's `backend/` (as in 9.4: copy a backup to your laptop and start that source against it with `ORDERS_DB=`). No new environment variable is required for the schema step (`STATIC_QR_IMAGE`, 11a.11, is optional); `TRUSTED_PROXIES` (11a.3) must be in `backend.env` **before** the customer host is opened to the public, or all customers share one limit.

**The public customer site release has one more rule: the Caddyfile goes last** (the same order as 7.3). The new `deploy/docker/Caddyfile` removes the website password from the customer host. Deployed alone, or before the new backend, it opens `POST /orders` to the internet against an old backend with client prices, no order keys and no limits. So: (1) dated backup, (2) `up -d backend` with `TRUSTED_PROXIES` set, (3) both web builds, then staff reload and sign in, (4) **check with the old Caddyfile still live** (customer site still behind the password): restaurant login shows the orders, a customer cash order appears on the restaurant screen and in the customer's banner, a status change works, (5) **only then** send the new Caddyfile and recreate caddy (`up -d --force-recreate caddy`, see below), and run the checks in 11a.7. Rolling the Caddyfile back means putting `import demo_gate` back under the customer host line. **Never roll the backend back while the customer host has no password** (an old backend reopens the order list and trusts client prices); put the gate back first, then roll back all four together: the old backend, the dated backup, both old web builds.

```bash
# 1. On the VM: backup first (11a.8)
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml run --rm backup
sudo ls -l /var/lib/food-orders/backups
```

```bash
# 2. On your laptop: send the new source (the three rsync lines of 11a.5), but
#    keep the new Caddyfile OUT: add `--exclude docker/Caddyfile` to the rsync
#    that sends `deploy/` (the pattern is relative to the `deploy/` folder being
#    sent; the container mounts that file, and a restart or recreate of Caddy
#    before step 5 would load it early). Do not recreate or restart caddy until
#    step 5.
#    NOT the web builds yet: Caddy serves them at once, and new apps against the
#    old backend break (no staff login, "Chuyển khoản" refused). They go in step 4.
# 3. On the VM: build (the running backend keeps running), then replace it
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml build backend
sudo docker compose -f deploy/docker/compose.yaml up -d backend
sudo docker compose -f deploy/docker/compose.yaml logs --tail 30 backend
sudo docker compose -f deploy/docker/compose.yaml ps
# 4. Only when the log shows the backend started: on your laptop, send the web
#    builds from the SAME revision (the two guarded rsync lines of 7.1), then
#    tell staff to hard-reload and sign in again.
# 5. Check the customer flow and the restaurant login with the old Caddyfile
#    still live. Only then, on your laptop, send the new Caddyfile alone:
#    rsync -a --chown=root:root --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" deploy/docker/Caddyfile SSH_USER@SERVER_IP:/opt/food-orders-src/deploy/docker/Caddyfile
#    then on the VM validate it with the compose service (it has the same image,
#    mounts and env file as the running caddy, so the gate values come from
#    `caddy.env`):
#    sudo docker compose -f deploy/docker/compose.yaml run --rm --no-deps --entrypoint caddy caddy validate --config /etc/caddy/Caddyfile
#    (unverified: nobody has run it; a failure here means do NOT recreate caddy),
#    then recreate caddy:
#    sudo docker compose -f deploy/docker/compose.yaml up -d --force-recreate caddy
```

**Rollback = rebuild the previous revision.** Check out the previous tag or commit on your laptop, send that source (the rsync lines of 11a.5), then `build backend` and `up -d backend` again. **This restores the program only, not the database** (as in 7.2): if the new version already ran a schema step, restore the backup from step 1 (11a.8).

**Changing a config file:**
- `backend.env` changed: `sudo docker compose -f deploy/docker/compose.yaml up -d --force-recreate backend`.
- `caddy.env` or the Caddyfile changed: `sudo docker compose -f deploy/docker/compose.yaml up -d --force-recreate caddy`. A plain `restart` may keep reading an old copy of the Caddyfile, because `rsync` replaces the file and the container mounts that one file. Unverified.

### 11a.7 Checks (the section 8 list, adapted)

All **unverified until you do them**:

1. `sudo docker compose -f deploy/docker/compose.yaml ps`: `backend` is `healthy`, `caddy` is running, `backup` is not listed (it only runs on request).
2. Items 1 and 2 of section 8 unchanged: `curl -sI https://customer.example.com/` is **200** with no password (public), `curl -sI https://restaurant.example.com/` is **401** without a login and **200** with it (`curl -sI -u demo https://restaurant.example.com/`), and `http://` redirects to `https://`. A first start fetches certificates, which needs DNS (6) to be right: `sudo docker compose -f deploy/docker/compose.yaml logs --tail 50 caddy`.
3. **Port 3000 is closed.** On the VM, `sudo ss -ltnp | grep 3000` must print **nothing** (in the systemd path it showed `127.0.0.1:3000`; here the backend is inside Docker and nothing is published). `sudo docker ps --format '{{.Names}}  {{.Ports}}'` must show the backend with `3000/tcp` and **no** `->` arrow; only `caddy` may show `0.0.0.0:80->80/tcp` and `0.0.0.0:443->443/tcp`. Then, from a **different machine or network** (a phone on mobile data): `curl -m 5 http://SERVER_IP:3000/menu` **must fail or time out**. If it answers, stop everything (`sudo docker compose -f deploy/docker/compose.yaml stop`) and fix the compose file before anything else. Remember that `ufw status` is not proof (11a.2).
4. Section 8 items 4 and 6 unchanged (phone on mobile data, order appears live, staff login works).
5. Orders survive `sudo docker compose -f deploy/docker/compose.yaml restart backend` and a full `sudo reboot` (both services have `restart: unless-stopped`, and Docker itself starts at boot: check `systemctl is-enabled docker`).
6. A photo copied as in 11a.9 shows on the menu over HTTPS.
7. A backup is created and a restore rehearsed (11a.8).
8. **After the release with schema steps 9 to 13:** section 8 items 9 to 13, with the Docker paths and commands:
   - version: `(cd / && sudo -u '#10001' sqlite3 -readonly /var/lib/food-orders/data/orders.db "PRAGMA user_version")` prints `15` (`14` for a release before the translated menu names; lower: the new backend isn't the one running, check `sudo docker compose -f deploy/docker/compose.yaml ps` and `logs backend`);
   - startup line: `sudo docker compose -f deploy/docker/compose.yaml logs backend 2>&1 | grep -F 'static QR transfer'` shows `static QR transfer: enabled` (the last line counts; if `STATIC_QR_IMAGE` is set, 11a.11); a `--tail 30` can miss it, the health check logs a request every 30 seconds;
   - the "Chuyển khoản" order (cancel it afterwards, so it stays out of the report), the signed-in status and menu changes, and the export password prompt: as items 11 and 12;
   - restart: after `sudo docker compose -f deploy/docker/compose.yaml restart backend`, staff must sign in again (item 13).
9. **The public customer site (section 8 items 14 to 19), with the Docker commands.** All unverified:
   - **The server checklist, in this order:** `sudo docker compose -f deploy/docker/compose.yaml config --quiet` prints nothing; `sudo docker compose -f deploy/docker/compose.yaml logs backend 2>&1 | grep -F 'trusted proxies'` shows `trusted proxies: 1` (not `trusted proxies: 2`, which would mean the default, and no `TRUSTED_PROXIES is invalid` line); `sudo docker network inspect food-orders_default` shows the subnet `172.30.0.0/24` and the caddy container at `172.30.0.10` (the network name starts with the Compose project name, which is the folder name of the compose file unless you set another: if `food-orders_default` isn't found, `sudo docker network ls` lists it); two phones on **different networks** (wifi and mobile data) behave as separate customers (section 8 item 19); `sudo docker compose -f deploy/docker/compose.yaml ps` and `sudo docker ps --format '{{.Names}}  {{.Ports}}'` show only 80 and 443 published.
   - **Does the real client address reach the backend (IPv6 and cellular)?** In Docker the address Caddy sees can be the Docker network's gateway instead of the customer, which is `172.30.0.1` here: that happens for IPv6 clients when the Docker daemon has no IPv6 support, and it can happen when Docker's userland proxy handles the connection. Check: `sudo docker compose -f deploy/docker/compose.yaml logs --tail 100 caddy` after loading the site from your phone **on mobile data**; the logged client address (turn on a `log` directive in the Caddyfile for the check if the container logs show none) must be the phone's public address, not `172.30.0.1`. If every IPv6 customer shows up as `172.30.0.1`, they all share one limit of 20 orders per 10 minutes. Two options: **publish no AAAA record** for the customer name (only IPv4 customers arrive, and an IPv4 customer's address is normally preserved), or **enable `ip6tables` in the Docker daemon** (`/etc/docker/daemon.json`, a sudo change that is yours to make; follow Docker's own page for the current settings). Which one applies is **unverified**: no agent ran Docker.

### 11a.8 Backups and restore (DOCKER9, DOCKER10)

The `backup` service in `compose.yaml` runs the same `deploy/backup.sh` in a small image (it has `sqlite3`; the backend image has none). One run writes a matching pair into `/var/lib/food-orders/backups/` (`orders-DATE.db` and `images-DATE.tar.gz`, last 14 kept, mode 600, owned by uid 10001, customer names inside). It has no network and is never started by `up`. It was built in 11a.5; run it any time:

```bash
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml run --rm backup
sudo ls -l /var/lib/food-orders/backups
```

Unverified: that `sqlite3 .backup` through the bind mount is safe while the backend is running (locking across containers). Run the first one at a quiet moment and rehearse the restore.

**Schedule it (DOCKER10, host cron).** Root's crontab, daily at 03:30 server time. Build the image **once by hand first** (the `--profile tools build backup` line in 11a.5), so cron never runs `apt-get` unattended. Keep `/opt/food-orders-src` owned by root, because cron runs as root and builds from those files if the image is missing.

```bash
sudo crontab -e
```

```
30 3 * * * umask 077; docker compose -f /opt/food-orders-src/deploy/docker/compose.yaml run --rm backup >> /var/log/food-orders-backup.log 2>&1
```

`umask 077` keeps the log private. Check the next day with `sudo tail -n 20 /var/log/food-orders-backup.log` and `sudo ls -l /var/lib/food-orders/backups`. **Unverified until you see the files appear.** An alternative with no backup image: `sqlite3` installed on the host (4.2) and `deploy/backup.sh` run as root with `ORDERS_DB=/var/lib/food-orders/data/orders.db IMAGES_DIR=/var/lib/food-orders/data/images BACKUP_DIR=/var/lib/food-orders/backups`; its files would then be owned by root, so the folder would no longer match what the compose service expects. Pick one way.

**Copy backups off the VM** (as 9.3; the folder is owner-only, so the remote `rsync` uses `sudo`):

```bash
# On your laptop:
install -d -m 700 ~/food-orders-backups
rsync -av --rsync-path="sudo rsync" -e "ssh -i ~/.ssh/food_orders_vm" SSH_USER@SERVER_IP:/var/lib/food-orders/backups/ ~/food-orders-backups/
```

**Restore rehearsal** (only reads; replace the date part with real file names):

```bash
# On the VM:
cd / && sudo -u '#10001' sqlite3 -readonly /var/lib/food-orders/backups/orders-2026-11-22-033000.db "PRAGMA integrity_check; PRAGMA user_version; SELECT count(*) FROM orders;"
sudo tar -tzf /var/lib/food-orders/backups/images-2026-11-22-033000.tar.gz | head
```

**Real restore, by hand** (only when you need it; there is no restore script). Stop the backend container, put the matching pair into the host folders, fix the ownership to uid 10001, start it:

```bash
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml stop backend
sudo cp -p /var/lib/food-orders/data/orders.db /var/lib/food-orders/data/orders.before-restore.db
sudo install -m 600 -o 10001 -g 10001 /var/lib/food-orders/backups/orders-2026-11-22-033000.db /var/lib/food-orders/data/orders.db
sudo rm -f /var/lib/food-orders/data/orders.db-wal /var/lib/food-orders/data/orders.db-shm /var/lib/food-orders/data/orders.db-journal
sudo tar -xzf /var/lib/food-orders/backups/images-2026-11-22-033000.tar.gz -C /var/lib/food-orders/data --no-same-owner
sudo chown -R 10001:10001 /var/lib/food-orders/data
sudo chmod 700 /var/lib/food-orders/data
sudo docker compose -f deploy/docker/compose.yaml up -d backend
```

Use the matching pair (same timestamp). The `cp -p` line errors harmlessly if there is no database yet. The archive's top folder is `images`, so it lands in `/var/lib/food-orders/data/images`; pictures that are not in the archive stay where they were. If the backup is from an older schema, the backend upgrades it on start. Losing the whole VM: as section 10, but with these Docker paths and `caddy.env` also recreated by hand (it is in no backup).

### 11a.9 Photos and menu edits with `sqlite3` (on the host paths)

The data folder is mode 700 and owned by uid 10001, so you use `sudo`; the `sqlite3` commands run as that uid so the files keep the right owner. Names and sizes: `CLAUDE.md` "Editing the menu". Take a backup before bigger edits (11a.8).

```bash
# On your laptop:
rsync -av -e "ssh -i ~/.ssh/food_orders_vm" ./photos/ SSH_USER@SERVER_IP:~/photos/
# On the VM:
sudo cp ~/photos/xoi-thit.webp /var/lib/food-orders/data/images/
sudo chown 10001:10001 /var/lib/food-orders/data/images/xoi-thit.webp
sudo -u '#10001' sqlite3 /var/lib/food-orders/data/orders.db "UPDATE menu_items SET image = 'xoi-thit.webp' WHERE id = 'xoi-thit'"
```

Other edits are the same: prefix the `sqlite3` command with `sudo -u '#10001'` and use `/var/lib/food-orders/data/orders.db`. The staff-only `PATCH /menu/{id}` and `POST /menu` routes work as before. (Running `sqlite3` on a database a container has open is the same as on the systemd path: SQLite handles it, and the backend waits up to 2 s for your write.)

### 11a.10 Extra caveats of the Docker path

- **Port 3000 is never published; Docker bypasses `ufw`.** Said above, repeated because it is the one mistake that removes the protection.
- **`backend.env` ownership differs:** root-owned for Docker, `food-orders`-owned for systemd. Do not point the systemd unit and Compose at the same file without checking the owner.
- **Staff login header:** `deploy/docker/Caddyfile` also drops `Authorization` (`header_up -Authorization`) and passes `X-Staff-Session`, as in 5.7; that is why the session token is its own header (`docs/staff-session-header-decision.md`).
- **The cross-site guard has the same limits as in section 11**, including that a hostile page on a sibling subdomain calls the other host as `same-site` and is not refused, and that a browser that sends no `Sec-Fetch-Site` header is not stopped.
- **Client address and Docker.** The per-client order limit needs the real address of each customer. `TRUSTED_PROXIES` (11a.3) must equal the Caddy container's address, and the check in 11a.7 item 9 shows whether IPv6 and cellular customers really arrive with their own address. Unverified.
- **`docker` group is root-equivalent**, and `env_file` values show in `docker inspect`.
- **Logs:** Docker keeps 3 files of 10 MB per container for the backend and Caddy (`compose.yaml`); the backend log holds order ids. The backup job writes to `/var/log/food-orders-backup.log` (cron redirect).
- **Not verified, all of it:** every command above; that `dart:3.14.0` exists and its Debian release matches `bookworm-slim` for the bundle; the hardening options (`read_only`, `cap_drop`, `tmpfs`, `mem_limit`) against the Dart bundle, SQLite and Caddy 2.6.2; `$` in the bcrypt hash through `env_file`; `sqlite3 .backup` across the bind mount; Docker's firewall rules together with `ufw` and Oracle's `iptables`; the ARM versus x86 image build; browser behaviour behind the gate.

### 11a.11 The payment QR image (`STATIC_QR_IMAGE`)

The cart's "Chuyển khoản" shows the payment service's QR picture (the shop's own code, with no amount in it). Turn it on once, and again whenever the QR changes:

1. Pick a **neutral** file name that follows the picture-name rule: lowercase letters, digits and `-`, starting with a letter or digit, at most 64 characters before the extension, ending `.png`, `.jpg`, `.jpeg` or `.webp`, at most 1 MiB, for example `qr-thanh-toan.png`. Never a name with an account number, a person's name or a bank detail: every visitor sees it.
2. Copy it into the images folder, owned by the container user and readable:

   ```bash
   # On your laptop:
   rsync -av -e "ssh -i ~/.ssh/food_orders_vm" ./qr-thanh-toan.png SSH_USER@SERVER_IP:~/photos/
   # On the VM:
   sudo cp ~/photos/qr-thanh-toan.png /var/lib/food-orders/data/images/
   sudo chown 10001:10001 /var/lib/food-orders/data/images/qr-thanh-toan.png
   sudo chmod 644 /var/lib/food-orders/data/images/qr-thanh-toan.png
   ```

3. Add `STATIC_QR_IMAGE=qr-thanh-toan.png` (your file name) to `/etc/food-orders/backend.env` with `sudoedit`.
4. Recreate the backend so it reads the file again: `sudo docker compose -f deploy/docker/compose.yaml up -d --force-recreate backend`.
5. `sudo docker compose -f deploy/docker/compose.yaml logs --tail 30 backend` must show `static QR transfer: enabled`. `disabled (missing or invalid: STATIC_QR_IMAGE)` means the name breaks the rule or the file isn't in the folder.
6. Open the customer site: the cart offers "Chuyển khoản". Scan the page's QR, and the downloaded file ("Tải mã QR"), with your own banking app. **Unverified by agents** (they can't scan).

- **Backups:** the picture sits in the images folder, which the existing backup already archives with `orders.db` (11a.8).
- **The images folder is public:** it holds only pictures. Never point `IMAGES_DIR` at the data folder itself, and never put database backups or other files in it: the route serves any file with a picture name and doesn't look inside it.
- **Who can swap the QR:** whoever can write `/var/lib/food-orders/data/images` or change `STATIC_QR_IMAGE` can make customers pay someone else. The backend never writes that folder, but in this compose layout it is inside the `/data` mount, which the backend must be able to write (for `orders.db`), so a separate read-only mount for the pictures is **not** set up. The folder sits inside `/var/lib/food-orders/data` (mode 700, uid 10001, 11a.3), so on the host only root and the container user (uid 10001) can write it; the backend container itself runs as that user and could write it. Keep the `docker` group empty or very short. A separate read-only images mount would need a `compose.yaml` change (a follow-up, not done).
- **Changing the QR:** save the new picture under a **new** file name, change `STATIC_QR_IMAGE` and recreate the backend (step 4). Under the same name, browsers may show or download the old picture for up to 5 minutes.

---

## 11b. DigitalOcean: step by step with Docker

**Nothing in this section has been run.** No agent has a DigitalOcean account, ran Docker, `sudo` or any DNS command. Every step is "unverified until you do it" (section 12). It is the DigitalOcean walkthrough of the Docker path (11a); DOCKER1 stays "alternative to systemd". The owner chose DigitalOcean as the provider (HOST1, 2026-11-25). The domain (HOST2) is **still open**: part 3 offers a free DuckDNS name as the default and a bought domain as the alternative, and you pick one.

**Prices, free credit and limits are not stated here.** DigitalOcean's plans, prices, trial credit, Reserved IP cost and bandwidth, and the limits of Let's Encrypt, DuckDNS and sslip.io change over time: **check them on the provider's own site before you rely on them.**

Placeholders: `SERVER_IP`, `SSH_USER`, `customer.example.com`, `restaurant.example.com` as in the rest of this guide. Names such as `myshop-order.duckdns.org` below are **examples only**. Never paste a real password, hash, token or key into the repo.

### 11b.1 Part 1: what runs where (Dockerisation of the three parts)

```
internet --443/80--> caddy container  (HTTPS, static files; shared password on the restaurant host only)
                       |-- /var/www/food-orders/customer    (read-only mount; web build)
                       |-- /var/www/food-orders/restaurant  (read-only mount; web build)
                       '-- /api/*  -->  backend container, backend:3000 (private Compose network, no published port)
database + pictures: /var/lib/food-orders/data     (host folder, mounted at /data in the backend container)
backups:             /var/lib/food-orders/backups  (host folder, written by the one-shot `backup` service)
secrets:             /etc/food-orders/backend.env, /etc/food-orders/caddy.env   (mode 600, root)
source on the Droplet: /opt/food-orders-src       (sent from the laptop with rsync)
```

| Part | How it is packaged | Built where | Details |
|---|---|---|---|
| **Backend** (Dart server) | a container, from `backend/Dockerfile` (service `backend` in `deploy/docker/compose.yaml`) | **on the Droplet**: `sudo docker compose -f deploy/docker/compose.yaml build backend` | 11a.5 |
| **Frontend** (customer and restaurant Flutter web apps) | **not containers.** Plain static files served by the stock `caddy:2.6.2` container through read-only mounts of `/var/www/food-orders/customer` and `/var/www/food-orders/restaurant` | **on your laptop** with `deploy/build.sh`, then `rsync` to the Droplet | 7.1, 11a.5, 11a.6 |
| **Database** | **there is no database server and no database container.** The database is one SQLite file, `orders.db`, inside the backend's data folder, with the menu pictures (`images/`) next to it | nothing to build | below |

Why the frontend is not in Docker: building Flutter inside Docker would need a Flutter image and a lot of RAM and time on a small Droplet, and the result is only static files. Caddy already serves static files, so no custom image is needed (DOCKER4).

**The database, plainly.** `orders.db` is a file in `/var/lib/food-orders/data` on the Droplet's disk. The backend container opens it through a host-folder mount (the folder is `/data` inside the container; the image sets `ORDERS_DB` and `IMAGES_DIR`). Consequences:

- **It survives** `docker compose down`, a container rebuild and a reboot, because the data is in a host folder, not in the container or a named volume. It is **not** lost when you rebuild the backend image.
- **It is deleted** when you destroy the Droplet (or its disk). DigitalOcean's own backup or snapshot options are separate and **not** part of this guide: check on their site what they cost and cover. The reliable copy is the one you pull to your laptop (11a.8, 9.3).
- **Backups** are made by the `backup` service (`sudo docker compose -f deploy/docker/compose.yaml run --rm backup`): a matching pair `orders-DATE.db` and `images-DATE.tar.gz` in `/var/lib/food-orders/backups`. Details: 11a.8.
- **Sizing:** one small SQLite file plus pictures (each under 1 MiB) needs little disk. The Droplet size is decided by RAM (below) and by how many backups and logs you keep (`df -h`). There is no database process eating memory.
- **No managed database** is used or needed at this size.

**Choosing the Droplet** (check DigitalOcean's current plans and prices on their site):

- **RAM: at least 1 GB.** The first image build downloads and compiles things; on 512 MB it may run out of memory. Fallback: add the swap file of 5.4 before building.
- **Region** decides latency to your customers and which CPU type is offered; pick one near them (the CPU architecture only matters if you copy built programs between machines: here the image is built on the Droplet, so it always matches).
- **Image:** Ubuntu LTS (the current one).
- **Authentication:** choose **SSH key** when you create it (paste the **public** key from 4.1, never the private one). Do not choose a password login.
- **Cloud Firewall (optional, recommended):** in the DigitalOcean control panel, a firewall that allows inbound only **22, 80 and 443** and attach it to the Droplet. If your own IP address or range is stable, allow port 22 **from that address only** (if your address changes you can still get in through the DigitalOcean console); keep 80 and 443 open to everyone (visitors and the certificate check need them). Until `ufw` is on (step 2) and this firewall is attached, the new Droplet is reachable from the whole internet on 22, 80 and 443, so do steps 1 and 2 promptly. It is a useful second layer **specifically for Docker**: ports a container publishes bypass `ufw` (11a.2), but a cloud firewall filters before the traffic reaches the machine. It does not replace the rule that the compose file never publishes 3000. Do not add a rule for 3000.
- **IP address:** a Droplet keeps its public IP until it is destroyed. A Reserved IP exists if you want an address you can move to a new Droplet; check its price on their site.

**First install, in order** (details in the linked section; do not skip the checklist in 11b.2):

1. Create the Droplet as above. Note `SERVER_IP`. DigitalOcean's Ubuntu images normally let you log in as `root` with your key; create a normal sudo user and use it from then on. **It needs passwordless sudo:** 11a.5 and 11a.8 run `ssh ... 'sudo mkdir ...'`, `rsync --rsync-path="sudo rsync"` and the backup pull with no terminal, so a sudo password prompt would make them fail. That is why the user is created without a password. Unverified:

   ```bash
   # On your laptop, first login as root once:
   ssh -i ~/.ssh/food_orders_vm root@SERVER_IP
   # On the Droplet, as root (SSH_USER is a name you choose; no password is set, you log in with the key):
   adduser --disabled-password --gecos "" quan38
   usermod -aG sudo quan38
   install -d -m 700 -o quan38 -g quan38 /home/quan38/.ssh
   install -m 600 -o quan38 -g quan38 /root/.ssh/authorized_keys /home/quan38/.ssh/authorized_keys
   echo 'quan38 ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-quan38
   chmod 440 /etc/sudoers.d/90-quan38
   visudo -c -f /etc/sudoers.d/90-quan38     # must say "parsed OK"; if not, rm the file before closing this session
   ```

   Trade-off: anyone who holds that SSH key is root-equivalent on the Droplet (no password stands in the way), so protect the private key (a passphrase, a file only you can read) and never copy it to a shared machine.

   From a **second** terminal, check `ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP` and `sudo -n true` (no prompt, no error) work before you close the root session. Do not add `SSH_USER` to the `docker` group (11a.2).

   **Then turn off root login over SSH.** Still in the root session:

   ```bash
   printf 'PermitRootLogin no\n' > /etc/ssh/sshd_config.d/10-no-root.conf
   sshd -t && systemctl reload ssh      # the service is `ssh` on Ubuntu; `sshd -t` must print nothing
   ```

   Keep the root session open, and from a fresh terminal confirm `ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP` still works and `root@SERVER_IP` is now refused. Check the effective setting with the `sshd -T` command of 4.2 (`permitrootlogin no`). A file in `sshd_config.d/` can be overridden by an earlier-sorted file that sets the same option, so trust the `sshd -T` output, not the file. Unverified.
2. System update, `ufw` and SSH checks: section 4.2 (SSH rule before `ufw enable`; only 22, 80, 443).
3. Install Docker Engine and the Compose plugin from Docker's official repository: 11a.2. Remember Docker bypasses `ufw`.
4. Folders, ownership and the two env files: 11a.3.
5. Domain and DNS (11b.3 below) **before** `up -d`.
6. Checklist, part A "before sending" (11b.2): rows marked A.
7. On your laptop, send the source and the web builds: the laptop part of 11a.5 (the `rsync` and `deploy/build.sh` lines; skip the build if you already did it in checklist row 9).
8. Checklist, part B "after sending, before `up -d`" (11b.2): rows marked B. Then the Droplet part of 11a.5: `build`, `up -d`.
9. Checks: 11b.2 "right after" (rows marked C), then 11a.7.
10. Schedule the backup (cron) and rehearse a restore: 11a.8. Add photos: 11a.9.

### 11b.2 Part 2: configuration before each deployment (checklist)

Run through this before the **first install and every release**. Commands are from the Droplet unless "laptop" is written. All unverified until you do them. The **When** column says when a row can be run: **A** = before sending the source and builds (step 6 of 11b.1), **B** = after sending, before `up -d` (step 8), **C** = after `up -d`. (On a release, A and B are the same visit; the order only matters on a first install, where `/opt/food-orders-src` and the web folders are still empty at A.)

Copy commands from the rendered page or from the code blocks, not from raw table text.

| # | When | Check | How | Why it matters |
|---|---|---|---|---|
| 1 | A | The two env files exist, are mode 600 and owned by root | `sudo ls -l /etc/food-orders/` (expect `-rw-------` and `root root` for `backend.env` and `caddy.env`) | they hold the staff password and the gate hash; any other mode leaks them |
| 2 | A | No placeholder is left in them | `sudo grep -n -e CHANGE-ME -e REPLACE_ME -e example.com /etc/food-orders/backend.env /etc/food-orders/caddy.env` must print **nothing** (it prints the matching lines, so read them in your terminal only; never paste the output anywhere) | `CHANGE-ME` keeps the staff routes off (403); `REPLACE_ME` as the hash means nobody can log in; `example.com` means no real certificate |
| 3 | A | Staff ID and password follow the rules | ID 1 to 64 printable characters; password **at least 12**, no Vietnamese accents (`openssl rand -hex 12` is safe); no `$` and no ` #` in values (11a.3). The backend log says `staff routes: enabled` after start | too short or invalid: staff routes stay off (403) |
| 4 | A | The staff password and the gate password are different, and the gate password is long and random. **Both gate values (`FOOD_ORDERS_AUTH_USER`, `FOOD_ORDERS_AUTH_HASH`) are set** | gate: 20 or more characters (`openssl rand -base64 18`); staff: a different value | the gate (restaurant host only) hash is costly to guess against; mixing them up locks the wrong people out; with the hash unset Caddy refuses to load the file and the **public customer host stops too** |
| 5 | A | `CUSTOMER_HOST` and `RESTAURANT_HOST` in `caddy.env` are the real names | `sudo grep -e '^CUSTOMER_HOST=' -e '^RESTAURANT_HOST=' /etc/food-orders/caddy.env` (host names are not secret) | an unset name falls back to `localhost` names (no certificate); a typo asks the certificate authority for the wrong name |
| 6 | A | DNS already points both names at `SERVER_IP` **before** `up -d` | laptop: `dig +short customer.example.com`, `dig +short restaurant.example.com` (or `nslookup`) must print `SERVER_IP` | Caddy asks for certificates on first start; failed attempts count against rate limits (11b.3) |
| 7a | A | `TRUSTED_PROXIES=172.30.0.10` is in `backend.env` and matches the caddy `ipv4_address` in `compose.yaml` | `sudo grep '^TRUSTED_PROXIES=' /etc/food-orders/backend.env`; `grep -n 'ipv4_address\|subnet' deploy/docker/compose.yaml`; after start the backend log shows `trusted proxies: 1` (11a.3) | wrong or missing: every customer shares one limit of 20 orders per 10 minutes |
| 7 | A | The shop and payment settings are the real ones | `SHOP_*` (all five) for the summary report and `STATIC_QR_IMAGE` with its picture in the images folder (11a.11) for "Chuyển khoản", in `backend.env` (11a.3, `CLAUDE.md` "Shop and bank settings"); the log shows `static QR transfer: enabled`. `BANK_*` only serve orders already stored with the suspended QR-with-amount transfer | unset: the summary report answers 503 and the cart offers cash only; a wrong picture sends customers' money to the wrong payee |
| 8 | B | The Compose file is valid | `cd /opt/food-orders-src && sudo docker compose -f deploy/docker/compose.yaml config --quiet` prints nothing | catches a missing env file or a typo before containers start |
| 9 | A laptop, B Droplet | The web builds are there and from the intended revision | laptop: `deploy/build.sh` (if not built yet), then `test -f build/customer/index.html && test -f build/restaurant/index.html`; build web and backend from the **same** commit (`git status` clean, `git log -1`). On a **backend update** (11a.6) the new builds go up only after `up -d backend`, so at checklist time the Droplet still shows the previous revision: check its part again after step 4 of 11a.6. Droplet: `ls /var/www/food-orders/customer/index.html /var/www/food-orders/restaurant/index.html` | an empty or missing folder with `rsync --delete` wipes the live site; mixed revisions can break the API contract |
| 10 | A | **Backend update only:** a dated backup was made first | `sudo docker compose -f deploy/docker/compose.yaml run --rm backup`, then `sudo ls -l /var/lib/food-orders/backups` shows a new pair | schema steps cannot be undone (steps 9 to 13 run on the first start of this version) |
| 11 | A | At least one backup copy is **off** the Droplet (not on a first install, when no backup exists yet) | laptop: the `rsync` pull of 11a.8, then check `~/food-orders-backups/` | a destroyed Droplet takes its disk and the on-disk backups with it |
| 12 | A | The data and backups folders exist and belong to uid 10001 | `sudo ls -ldn /var/lib/food-orders/data /var/lib/food-orders/backups` shows `10001 10001` and mode `drwx------` | a missing folder stops the container (on purpose); the wrong owner makes the database read-only or fail |
| 13 | C | Only 80 and 443 are published; 3000 is not | `sudo docker ps --format '{{.Names}}  {{.Ports}}'`: `backend` shows `3000/tcp` with **no** `->`; `sudo ss -ltn 'sport = :3000'` prints only its header line; from another machine `curl -m 5 http://SERVER_IP:3000/menu` fails or times out (11a.7 item 3) | a published 3000 skips the restaurant password, the customer allow-list, the 64 KB limit and the cross-site guard; `ufw status` is no proof because Docker bypasses it |
| 14 | A | Disk space and memory | `df -h /`, `free -m` (and `sudo du -sh /var/lib/food-orders/*`) | a full disk breaks SQLite writes and backups; low memory kills the image build (add swap, 5.4) |
| 15 | A | The clock is right | `timedatectl` shows `System clock synchronized: yes` | the server clock decides the 5-minute payment expiry and the certificate validity |
| 16 | A | Known risks are accepted | `caddy:2.6.2` is a **November 2022** release (accepted risk, revisit by 2027-03-01, DOCKER5); `dart:3.14.0`, `debian:bookworm-slim` and the Caddy image are **not pinned by digest** (DOCKER2); the hardening options are unverified (11a.5, 11a.10) | so you know what to look at if a build or start fails |
| 17 | A | Nobody has typed `down -v` | never run `docker compose down -v`; plain `down` or `stop` is fine | `-v` deletes `caddy_data` (certificates, ACME account) and a re-request can hit the certificate rate limit |

**Right after the deployment** (`up -d`, then the checks of 11a.7):

1. `sudo docker compose -f deploy/docker/compose.yaml ps`: `backend` is `healthy`, `caddy` is running.
2. `curl -sI https://customer.example.com/` is **200** with no password (the customer host is public). `curl -sI https://restaurant.example.com/` is **401** without the gate password and **200** with it (`curl -sI -u demo https://restaurant.example.com/` asks for the password at a prompt); `http://` redirects to `https://`.
3. A staff-only route answers **401** without the staff headers and works with the staff ID and password (for example the staff login in the restaurant app, or the export dialog).
4. Place a test order on the customer site (phone on mobile data); it appears **live** on the restaurant site (this is the stream).
5. `sudo docker compose -f deploy/docker/compose.yaml logs --tail 50 backend` shows `staff routes: enabled` and no errors; `logs --tail 50 caddy` shows no certificate errors.
6. The port check of row 13 again.
7. The checks of 11a.7 item 9 (staff routes 404 on the customer host, a cross-site POST 403, `trusted proxies: 1`, two phones on different networks, and the IPv6 / cellular address check). They matter most on a first public release. The release order (backup, new backend, both web builds, check with the **old** Caddyfile, Caddyfile last) is in 11a.6.

### 11b.3 Part 3: domain setup

**Why a name is needed.** The app is served over HTTPS and this setup is built on host names: Caddy asks a public certificate authority (Let's Encrypt by default) for a certificate **per name**, and the config here has no IP-address option. Check Let's Encrypt's current rules on their site rather than relying on this sentence. The app needs **two** names, one for the customer site and one for the restaurant site (`CUSTOMER_HOST` and `RESTAURANT_HOST`), both pointing at the same Droplet IP. Which option you pick is the owner's decision (HOST2).

**Option A, free, the default: DuckDNS** (https://www.duckdns.org). Its terms, limits and availability: **check on their site.**

1. Sign in on the DuckDNS site and create **two** subdomains, for example (examples only) `myshop-order` and `myshop-kitchen`, giving `myshop-order.duckdns.org` and `myshop-kitchen.duckdns.org`.
2. For **each** subdomain, set the current IP to `SERVER_IP` (the DuckDNS page has a field for it). The DuckDNS **token** on that page is a secret: keep it in your password manager, never in the repo, and you do not need it on the Droplet as long as the IP does not change.
3. Check from your laptop (both must print `SERVER_IP`; a change can take a few minutes):

   ```bash
   dig +short myshop-order.duckdns.org
   dig +short myshop-kitchen.duckdns.org
   # or: nslookup myshop-order.duckdns.org
   ```

4. Put the two names in `/etc/food-orders/caddy.env` (edit with `sudoedit`, not `install`, if the file exists, see 11a.3):

   ```
   CUSTOMER_HOST=myshop-order.duckdns.org
   RESTAURANT_HOST=myshop-kitchen.duckdns.org
   ```

   (examples: use your own names). Then `up -d` (11a.5) or, if Caddy already runs, `sudo docker compose -f deploy/docker/compose.yaml up -d --force-recreate caddy`.
5. Caddy requests the certificates **by itself** on first start, once DNS points at the Droplet and ports 80 and 443 reach the container. You do nothing else.
6. **If the IP changes:** a Droplet keeps its IP until destroyed, so normally nothing. After a rebuild on a new Droplet, set the new `SERVER_IP` on the DuckDNS page for both names. A Reserved IP avoids that (check its price on DigitalOcean's site). A free DNS name is as reliable as the service behind it: for a real shop prefer option C.

**Option B, quick test only: sslip.io / nip.io style names.** These services answer DNS queries with the IP written inside the name, so no account or DNS edit is needed. Example (documentation address, not yours): `customer.203-0-113-10.sslip.io` and `restaurant.203-0-113-10.sslip.io` for the IP `203.0.113.10`. Check the exact spelling rules on sslip.io's site, and verify with `dig +short` as above. Warning: such names are shared by many users, so **certificate rate limits that count per registered domain are shared with everyone else using it**, and a certificate request may already be refused. Check their pages and Let's Encrypt's rate-limit page **before relying on it**. Use it for a first trial, not for the shop.

**Option C, paid: your own domain** (the owner's decision, HOST2). Buy a domain at any registrar (cost and rules are the registrar's). Add **two A records**, `customer` and `restaurant`, both with value `SERVER_IP` (the table in section 6), at the registrar's DNS or at DigitalOcean DNS if you move the name servers there. Use a **low TTL** (for example 300 seconds) while you set up and test, and raise it later. Add AAAA records only if the Droplet has working IPv6 and the firewall allows it. Names then look like `customer.yourshop.example` (example only).

**Not recommended:** free top-level-domain services of the `.tk` / `.ml` kind. They have been unreliable and can be withdrawn without notice.

**Confirm HTTPS works:**

```bash
curl -sI https://CUSTOMER_HOST/        # expect HTTP/2 200 (the customer site has no password)
curl -sI http://CUSTOMER_HOST/         # expect a redirect to https://
```

(replace `CUSTOMER_HOST` with your real name), then open it in a browser: a lock icon and no certificate warning.

**If the certificate fails**, first read what Caddy says: `cd /opt/food-orders-src && sudo docker compose -f deploy/docker/compose.yaml logs --tail 100 caddy`. Typical causes:

- **DNS does not point at the Droplet yet** (or points at an old IP): `dig +short` must print `SERVER_IP` for both names. Wait for it, then recreate Caddy as above. Do not keep restarting while DNS is wrong: failed attempts count against the authority's limits.
- **Port 80 or 443 is blocked:** by `ufw` (`sudo ufw status` must allow 80 and 443), by the DigitalOcean Cloud Firewall, or because another program holds the port (for example the systemd Caddy of the other path: `sudo systemctl disable --now caddy`). Port 80 matters even if you only use HTTPS, because the authority checks through it.
- **Wrong name in `caddy.env`:** a typo, a leftover `example.com`, or an unset name (then Caddy uses the local-only `localhost` names and asks for nothing).
- **Rate limit:** the authority refuses for a while after repeated failures or too many requests for the same names. The log says so. **Wait; do not repeat `docker compose down -v`** (it deletes the saved certificates and ACME account, which makes this worse). Limits and wait times: check the Let's Encrypt site. Meanwhile you can test with option A or C names you have not used yet.
- After fixing the cause, `up -d --force-recreate caddy` makes Caddy retry.

**Two different passwords.** The **shared gate password** (Caddy basic auth, `FOOD_ORDERS_AUTH_USER` and the hash in `caddy.env`) is what staff type to open the **restaurant** site; the customer site has none. The **staff ID and password** (`STAFF_ID` and `STAFF_PASSWORD` in `backend.env`) are what the restaurant app sends for staff-only actions (confirm payment, menu edits, export). They are separate values in separate files; do not reuse one for the other.

### 11b.4 What this section does not verify

Everything: creating the Droplet, the sudo user steps, the cloud firewall, Docker on a DigitalOcean Ubuntu image, the image build on the chosen size, DuckDNS and sslip.io behaviour, certificate issuance, and all items in 11a.10. The acceptance rows are in section 12.

---

## 12. Acceptance status

| Item | Status |
|---|---|
| Commands accurate and safe, no secrets in this file | reviewed by the reviewers; **commands not run** |
| Owner can follow this end to end on a fresh VM | **unverified**, until you complete it |
| Phone on mobile data reaches the customer site (no password), the order appears live on the restaurant site | **unverified** |
| Restaurant site asks for the website password (401 without it, 200 with it) | **unverified** |
| Customer site opens with no password: `curl -sI https://<customer>/` is 200 | **unverified** |
| Customer allow-list: the staff routes (`POST /api/staff/login`, `GET /api/orders`, `GET /api/orders/stream`, `PATCH /api/orders/x`) answer 404 on the customer host; a cross-site POST answers 403 on both hosts | **unverified** |
| Per-client order limit with two phones on different networks (they do not share one bucket); the real client address arrives, also for IPv6 and cellular customers (Docker: not `172.30.0.1` for everyone) | **unverified** |
| Release order for the public customer site (backup, new backend, both builds, check with the old Caddyfile, Caddyfile last) followed once | **unverified** |
| Orders survive a service restart and a reboot | **unverified** |
| Port 3000 closed from outside, 80 redirects to 443 | **unverified** |
| Backup created and restore rehearsed | **unverified** |
| Docker path: image builds (`dart:3.14.0` tag exists, bundle runs on `bookworm-slim`), stack starts, backend `healthy` | **unverified** (files written, not run) |
| Docker path: login to the gate works with the `$2a$` hash read from `env_file` (single quotes) | **unverified** |
| Docker path: port 3000 not reachable from another machine, only 80 and 443 published (`ufw status` is no proof) | **unverified** |
| Docker path: hardening options (`read_only`, `cap_drop`, `tmpfs`, `mem_limit`) work with the Dart bundle, SQLite and Caddy 2.6.2 | **unverified** |
| Docker path: `docker compose run --rm backup` makes a pair, cron runs it, restore rehearsed and a real restore tried | **unverified** |
| Docker path: orders survive a container restart and a reboot | **unverified** |
| DigitalOcean (11b): the Droplet, sudo user, optional cloud firewall and Docker install steps work as written, and the Droplet can build the image | **unverified** |
| DigitalOcean (11b): both names resolve to the Droplet (DuckDNS or a bought domain) and Caddy gets certificates on first start | **unverified** |
| DigitalOcean (11b): the pre-deployment checklist (11b.2) is complete and its checks pass on a real Droplet, including port 3000 closed from another network | **unverified** |
