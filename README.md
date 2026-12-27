# food_orders

[![CI](https://github.com/longlh-non/food_orders_v2/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/longlh-non/food_orders_v2/actions/workflows/ci.yml)

A restaurant ordering system: a web app where customers order, a web app where staff handle the orders, and one backend behind both. New orders reach the staff screen live.

Personal project, developed with [Claude Code](https://claude.com/claude-code) (see [How it is built](#how-it-is-built)).

## What it does

- **Customers** browse the menu, add toppings and drinks, choose cash or bank transfer by QR code, and follow their own orders live.
- **Staff** sign in, see orders as they arrive, confirm payments, update order status, edit the menu, and export monthly reports.
- **Both apps** can switch between 10 languages. Vietnamese is the default; most of the other translations are machine-made and not yet checked by fluent speakers.

## Architecture

```
customer app (Flutter web) ---+
                              +--> Caddy --> Dart backend (shelf) --> SQLite
restaurant app (Flutter web) -+               |
          ^                                   |
          +---- live orders (Server-Sent Events)
```

| Path | Contents |
|---|---|
| `lib/customer/`, `lib/restaurant/` | The two apps. They never import each other. |
| `lib/shared/` | Models, API client, translations and theme used by both |
| `backend/` | REST API and live order streams |
| `deploy/` | Caddy, systemd, Docker and backup files |

Some design choices:

- **The server sets prices.** It looks up every dish and topping in the menu and ignores the prices a client sends.
- **Customers see only their own orders.** Each order has its own key; the full feed needs a staff session.
- **Order requests are rate limited** per client address, with an overall ceiling.
- **State management is plain `ChangeNotifier`.** The apps are small enough not to need a framework.

## Run it locally

Needs Flutter 3.47.7 (the version CI uses). Install the dependencies once:

```bash
make bootstrap
```

Then run each of these in its own terminal, from the project folder:

```bash
cd backend && dart run bin/server.dart
flutter run -t lib/customer/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8080
flutter run -t lib/restaurant/main.dart -d web-server --web-hostname=0.0.0.0 --web-port=8081
```

The apps call the backend under `/api`, so they also need the reverse proxy. The [local runbook](docs/runbook-local.md) covers that, plus the staff login and payment settings.

## Tests and CI/CD

`make check` runs the formatting check, the import-boundary check, static analysis, and the tests for the apps and the backend.

GitHub Actions runs the same command on every pull request and every push to `main`, then builds both apps. Pushing a version tag (`v*`) repeats those checks and, if they pass, deploys to a DigitalOcean server. See the [deploy guide](docs/deploy.md).

## How it is built

The code is written with Claude Code inside a fixed workflow: plan a task, implement it, run the checks, review it independently, then fix what the review found. The rules are in [CLAUDE.md](CLAUDE.md), the commands and reviewer roles in [`.claude/`](.claude), and the task cards and review reports in [`docs/tasks/`](docs/tasks) and [`docs/reviews/`](docs/reviews).

The workflow is adapted from [flutter-ai-harness](https://github.com/bladeofgod/flutter-ai-harness) (MIT). [CLAUDE.md](CLAUDE.md) lists what was left out, and the licence is in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
