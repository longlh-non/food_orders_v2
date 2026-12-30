# CI/CD: how code gets from a branch to the live shop

**Read this first** if you are an agent (or a person) about to commit, push,
merge, tag or deploy. State recorded 2026-12-10.

Never write real server addresses, user names, passwords or keys in this file
or any file in the repo. Use `SERVER_IP`, `SSH_USER`, `CUSTOMER_HOST`,
`RESTAURANT_HOST`.

## 1. The short version

```
branch -> commit -> push -> pull request (CI) -> merge to main (CI)
       -> tag vX.Y on main (CI + deploy) -> owner approves -> live
```

**Only a pushed `v*` tag deploys.** Commits, pushes, pull requests and merges
never change the live site.

## 2. Git workflow

| Kind of work | Branch name | Commit prefix |
|---|---|---|
| New feature | `feat/short-name` | `feat(scope):` |
| Bug fix or debugging | `fix/short-name` | `fix(scope):` |
| Dependency or tooling update | `chore/short-name` | `chore(scope):` |
| Documentation | `docs/short-name` | `docs:` |

```bash
# 1. start from the latest main
git switch main && git pull
git switch -c fix/short-name

# 2. change the code and its tests, then run every gate
make check

# 3. commit only the files of this task, by name (never `git add -A`)
git add path/one path/two
git commit

# 4. push
git push -u origin fix/short-name
```

5. Open a pull request into `main`:
   `https://github.com/longlh-non/food_orders_v2/compare/main...fix/short-name?expand=1`
   (the `gh` command is not installed on the owner's machine).
6. Wait for CI to pass, then merge on GitHub.
7. Release, only when the owner wants it live:

```bash
git switch main && git pull        # without this you tag old code
git tag -l 'v*' --sort=v:refname   # find the last number used
git tag v1.2
git push origin v1.2
```

8. The owner approves the run in the **Actions** tab, then checks both sites.

### Rules for agents

- Commit, push, open or merge a pull request, tag, or delete anything on
  GitHub **only when the owner asks in the current task**. One approval does not
  cover the next step: "commit" is not "push", and "merge" is not "deploy".
- Never approve a deployment. That is the owner's check.
- Never commit straight to `main`, force-push, or move a published tag.
- Edits to `.github/**`, `deploy/**`, `Makefile` or `CLAUDE.md` need the
  owner's approval for that task (`CLAUDE.md`, "Safety policy").
- Never run `sudo` or log in to the server. Print the commands for the owner.
- Say "passed" only for a gate or run you saw finish. Otherwise say
  "unverified".
- Before committing, check `git status` for changes that are not yours and
  leave them out.

## 3. What GitHub runs

| File | Runs on | Does |
|---|---|---|
| `.github/workflows/ci.yml` | pull request, push to `main`, called by Deploy | `make check`, then builds both web apps, compiles the backend, uploads the artifacts `customer-web` and `restaurant-web` (kept 7 days) |
| `.github/workflows/deploy.yml` | push of a `v*` tag | runs `ci.yml`, then the `deploy` job in the `production` environment |
| `.github/dependabot.yml` | weekly | opens update pull requests (`sqlite3` always needs a human look) |

The Flutter version is pinned in `ci.yml` (two places) and updated by hand.

The `deploy` job downloads the two web builds, uploads them and `backend/` with
`rsync` over SSH to `deploy@SERVER_IP:incoming/`, then runs
`sudo /usr/local/sbin/food-orders-deploy` on the server.

## 4. What the server does

The script lives **only on the server** (`/usr/local/sbin/food-orders-deploy`);
its text is in `docs/github-actions-deploy.md` step 3. If you change one, change
the other.

1. Locks, copies the upload to a private folder, rejects symlinks and missing
   files.
2. Backs up the database and pictures. Stops if that fails.
3. Tags the running image `food-orders-backend:previous`.
4. Copies the new source into `/opt/food-orders-src/backend/` and builds.
5. Starts the backend and waits for its health check (`GET /menu`). If it is
   unhealthy, it restores the previous image and fails.
6. Only then publishes the web builds, keeping the old ones in
   `/var/lib/food-orders-deploy/`.

**Not deployed by a tag:** `compose.yaml`, the Caddyfile, the env files in
`/etc/food-orders/`, menu pictures, and the script itself. The owner changes
these by hand (`docs/deploy.md` 11a).

## 5. Server and GitHub setup

How to set it up from nothing: `docs/github-actions-deploy.md` (and
`docs/deploy.md` 11b for the first install).

| Item | Where |
|---|---|
| Docker stack | `/opt/food-orders-src`, `deploy/docker/compose.yaml` |
| Web files | `/var/www/food-orders/{customer,restaurant}` |
| Data and backups | `/var/lib/food-orders/{data,backups}` |
| App secrets | `/etc/food-orders/backend.env`, `caddy.env` (never in CI or the repo) |
| Deploy user | `deploy`, SSH key only, may run just the deploy script with `sudo` |
| GitHub environment | `production`: required reviewer, `v*` tags only |
| Environment secrets | `DEPLOY_SSH_KEY`, `DEPLOY_HOST`, `DEPLOY_KNOWN_HOSTS` |

Whoever holds the deploy key can upload backend code that reads customer data.
Keep the required reviewer on.

## 6. Rollback

- **Automatic:** only the backend program, and only when its health check fails.
- **By hand:** put a new tag on an older good commit that already has
  `deploy.yml`, and push it:

  ```bash
  git tag v1.3 GOOD_COMMIT && git push origin v1.3
  ```

- **The database is never rolled back.** If the newer version ran a schema step,
  the older program may not understand it: restore the dated backup by hand
  (`docs/deploy.md` 11a.8). Read the rollback warnings in `CLAUDE.md`
  ("Order rules" and "Storage") first.

## 7. When something fails

| Symptom | Cause and fix |
|---|---|
| CI fails at `make check` | Reproduce with `make check`, fix on a branch. Local Flutter is newer than CI's, so a formatting difference can appear only in CI. |
| `Permission denied (publickey)` | The key in `DEPLOY_SSH_KEY` does not match `/home/deploy/.ssh/authorized_keys`. Test with `ssh -i KEY -o IdentitiesOnly=yes deploy@SERVER_IP whoami`. |
| `Host key verification failed` | `DEPLOY_KNOWN_HOSTS` is wrong, or its address differs from `DEPLOY_HOST`. |
| SSH times out | A firewall blocks port 22 from GitHub's runners. |
| `a password is required` / `a terminal is required` | The `sudoers` rule does not match the script path. |
| `missing: ...` | The upload did not arrive in `incoming/`. |
| `unhealthy: rolling back` | The new backend did not start. Read the log lines above it. |
| HTTP 500 on GitHub itself | Check https://www.githubstatus.com and retry. From the site or the job's last step, read the backend log. |
| Browser pop-up asking for a password | Caddy's shared password. It is normal on the restaurant site; a tag does not change the Caddyfile. |

Backend log, on the server:

```bash
cd /opt/food-orders-src
sudo docker compose -f deploy/docker/compose.yaml logs --tail 50 backend
```

To remove a failed run: Actions tab, open it, cancel if still running, then
**⋯ → Delete workflow run**. This does not undo a deploy or remove the tag.

## 8. Status and history

- Both workflow files are on `main` (commit `2ad6cb1`). Tags `v1.0` and `v1.1`
  both point at `24222b2`.
- **Unverified:** no agent has seen a deploy run succeed, or logged in to the
  server. The owner reported one run failing with `Permission denied
  (publickey)` and later a 500; their resolution is not recorded here. Update
  this section when a run is confirmed.
- **Superseded:** the cards `docs/tasks/cd-server-deploy-script.md` and
  `cd-github-deploy-workflow.md`, and decisions D7 and D8 in
  `docs/ci-cd-decisions.md`, describe a systemd layout (`releases/`, `current`,
  health check on `127.0.0.1:3000`). The server uses Docker, so do not run those
  cards as written. Neither card has had an independent review of this setup.
