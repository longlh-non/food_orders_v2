# Deploy to the Droplet with GitHub Actions

First-time setup only. For the day-to-day workflow and rules, see `docs/ci-cd.md`.

Pushing a version tag tests, builds and deploys, after you approve it.
**Nothing here has been run yet.** Replace `SSH_USER` (your admin user) and
`SERVER_IP` everywhere.

"Laptop" means your computer. "Droplet" means the server, after
`ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP`.

## Step 1: deploy once by hand

Follow `docs/deploy.md` 11b and its 11b.2 checklist. Before going on:

- [ ] both sites open on your domains over HTTPS
- [ ] a test order reaches the restaurant screen
- [ ] the backup has run once
- [ ] `sudo docker image ls` (Droplet) lists `food-orders-backend`

## Step 2: create a deploy user

Laptop:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/food_orders_deploy -N "" -C github-deploy
```

Droplet:

```bash
sudo adduser --disabled-password --gecos "" deploy
sudo install -d -m 700 -o deploy -g deploy /home/deploy/.ssh /home/deploy/incoming /home/deploy/incoming/web
```

Laptop:

```bash
sed 's/^/restrict /' ~/.ssh/food_orders_deploy.pub |
  ssh -i ~/.ssh/food_orders_vm SSH_USER@SERVER_IP \
  'sudo install -m 600 -o deploy -g deploy /dev/stdin /home/deploy/.ssh/authorized_keys'
```

- [ ] `ssh -i ~/.ssh/food_orders_deploy deploy@SERVER_IP whoami` prints `deploy`

## Step 3: add the server script

Droplet: `sudo nano /usr/local/sbin/food-orders-deploy`, paste, save
(`Ctrl+O`, `Enter`, `Ctrl+X`).

```bash
#!/usr/bin/env bash
set -euo pipefail

IN=/home/deploy/incoming
SRC=/opt/food-orders-src
WEB=/var/www/food-orders
PREV=/var/lib/food-orders-deploy
IMG=food-orders-backend
compose() { docker compose -f "$SRC/deploy/docker/compose.yaml" "$@"; }

exec 9>/run/food-orders-deploy.lock
flock -n 9 || { echo "another deploy is running" >&2; exit 1; }

# Copy the upload to a root-only folder, reading it as the deploy user.
STAGE=$(mktemp -d)
trap 'rm -rf -- "$STAGE"' EXIT
runuser -u deploy -- tar -C "$IN" -cf - backend web |
  tar -C "$STAGE" --no-same-owner --no-same-permissions -xf -
[[ -z $(find "$STAGE" -type l -print -quit) ]] || { echo "symlink in upload" >&2; exit 1; }
for f in backend/Dockerfile web/customer-web/index.html web/restaurant-web/index.html; do
  [[ -f $STAGE/$f ]] || { echo "missing: $f" >&2; exit 1; }
done

echo "== backup"
compose run --rm -T backup </dev/null

echo "== build"
docker tag "$IMG:latest" "$IMG:previous"
rsync -a --delete --exclude data/ "$STAGE/backend/" "$SRC/backend/"
compose build backend

echo "== start backend"
if ! compose up -d --wait --wait-timeout 120 backend; then
  echo "unhealthy: rolling back the program (NOT the database)" >&2
  compose logs --tail 40 backend >&2
  docker tag "$IMG:previous" "$IMG:latest"
  compose up -d --no-build --wait backend
  exit 1
fi

echo "== publish web"
for app in customer restaurant; do
  mkdir -p "$PREV/$app"
  rsync -a --delete "$WEB/$app/" "$PREV/$app/"
  rsync -a --delete --delay-updates --chown=root:root --chmod=D755,F644 \
    "$STAGE/web/$app-web/" "$WEB/$app/"
done
docker image prune -f >/dev/null
echo "== done"
```

Droplet, to let `deploy` run only this script:

```bash
sudo chmod 755 /usr/local/sbin/food-orders-deploy
echo 'deploy ALL=(root) NOPASSWD: /usr/local/sbin/food-orders-deploy ""' |
  sudo tee /etc/sudoers.d/91-food-orders-deploy
sudo chmod 440 /etc/sudoers.d/91-food-orders-deploy
sudo visudo -c -f /etc/sudoers.d/91-food-orders-deploy
```

- [ ] the last command says `parsed OK`

## Step 4: test the script from your laptop

From the project folder, at a quiet time. Keep `--exclude data/`: that folder
holds your local customer data.

```bash
deploy/build.sh
export RSYNC_RSH="ssh -i $HOME/.ssh/food_orders_deploy"
rsync -a --delete build/customer/   deploy@SERVER_IP:incoming/web/customer-web/
rsync -a --delete build/restaurant/ deploy@SERVER_IP:incoming/web/restaurant-web/
rsync -a --delete --exclude data/ --exclude .dart_tool/ --exclude build/ backend/ deploy@SERVER_IP:incoming/backend/
$RSYNC_RSH deploy@SERVER_IP sudo /usr/local/sbin/food-orders-deploy
unset RSYNC_RSH
```

- [ ] it ends with `== done` and both sites work

## Step 5: configure GitHub (in the browser, on your repository)

1. **Settings → Environments → New environment**, name it `production`.
2. Add yourself under **Required reviewers** (on a private repository this
   depends on your GitHub plan).
3. Under **Deployment branches and tags**, allow only tags matching `v*`.
4. Add three **environment secrets**:

| Secret | Value |
|---|---|
| `DEPLOY_SSH_KEY` | the whole private file `~/.ssh/food_orders_deploy` |
| `DEPLOY_HOST` | `SERVER_IP` |
| `DEPLOY_KNOWN_HOSTS` | `SERVER_IP`, a space, then the output of `cat /etc/ssh/ssh_host_ed25519_key.pub` on the Droplet |

Port 22 must be reachable from GitHub's runners, not only from your own IP.

## Step 6: add the workflow

In `.github/workflows/ci.yml`, add one line under `on:` (indented like `push:`):

```yaml
  workflow_call:
```

Create `.github/workflows/deploy.yml`:

```yaml
name: Deploy
on:
  push:
    tags: ['v*']
permissions:
  contents: read
jobs:
  ci:
    uses: ./.github/workflows/ci.yml
  deploy:
    needs: ci
    runs-on: ubuntu-latest
    timeout-minutes: 30
    environment: production
    concurrency:
      group: deploy
      cancel-in-progress: false
    steps:
      - uses: actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09 # v5.1.0
        with:
          persist-credentials: false
      - uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
        with:
          path: release
      - name: Upload and deploy
        env:
          KEY: ${{ secrets.DEPLOY_SSH_KEY }}
          KNOWN: ${{ secrets.DEPLOY_KNOWN_HOSTS }}
          HOST: ${{ secrets.DEPLOY_HOST }}
        run: |
          set -euo pipefail
          install -m 700 -d ~/.ssh
          (umask 077; printf '%s\n' "$KEY" > ~/.ssh/id)
          printf '%s\n' "$KNOWN" > ~/.ssh/known_hosts
          export RSYNC_RSH="ssh -i $HOME/.ssh/id -o StrictHostKeyChecking=yes"
          rsync -a --delete release/ "deploy@$HOST:incoming/web/"
          rsync -a --delete --exclude data/ --exclude .dart_tool/ backend/ "deploy@$HOST:incoming/backend/"
          $RSYNC_RSH "deploy@$HOST" sudo /usr/local/sbin/food-orders-deploy
```

## Step 7: release

Commit, push to `main`, wait for CI to pass, then:

```bash
git tag v1.0
git push origin v1.0
```

Open the run in the **Actions** tab and approve it.

- [ ] the run is green and both sites work

Next releases: the same, with `v1.1`, `v1.2` and so on.

## Keep in mind

- **Rollback** restores the old program, not the database. Restoring a backup
  is manual (`docs/deploy.md` 11a.8).
- **Not deployed by this:** the Caddyfile and `compose.yaml`. Change them by hand.
- **First public release:** do it by hand (`docs/deploy.md` 11a.6).
- **CI key:** anyone holding it could upload code that reads your orders, so
  keep the approval step on.
