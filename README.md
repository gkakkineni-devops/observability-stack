# observability-stack

[![ci](https://github.com/gkakkineni-devops/observability-stack/actions/workflows/ci.yml/badge.svg)](https://github.com/gkakkineni-devops/observability-stack/actions/workflows/ci.yml)

A small monitoring setup I built to practice alerting the way I'd want it done on a real team. It runs on Docker Compose with one command, and CI checks every piece of it on each push.

This is a learning project. It is not code from my job, and the demo service only exists to give Prometheus something to watch.

## What's in it

| Piece | What it does |
|---|---|
| `app/` | A tiny Python service. `/work` answers after a random delay and fails some of the time. You can change the failure rate and latency while it runs. |
| Prometheus | Scrapes the app, node-exporter, itself and Alertmanager every 5 seconds. |
| Recording rules | Request rate, error ratio (5m and 1h) and p95 latency, worked out once so dashboards and alerts share the same numbers. |
| Alert rules | Instance down, fast error-budget burn, high error ratio, high p95 latency, and a disk that will fill in 4 hours, and memory above 90% for 10 minutes. |
| Alertmanager | Groups alerts, sends them to a webhook, and mutes warnings when a critical alert is already firing for the same job. |
| Grafana | A "Service overview" dashboard (targets up, alerts firing, request rate, errors, latency, disk), provisioned from files so nothing is set up by hand. |

## How it fits together

```mermaid
flowchart LR
    app[demo-app] -->|metrics| prom[Prometheus]
    node[node-exporter] -->|metrics| prom
    prom -->|rules and alerts| am[Alertmanager]
    am -->|webhook| app
    prom -->|queries| graf[Grafana]
```

Prometheus pulls metrics from the app and node-exporter, runs the recording and alert rules, and hands firing alerts to Alertmanager. Alertmanager posts them to a webhook on the demo app, which just logs them. Grafana reads everything straight from Prometheus.

## Run it

You need Docker with Compose.

```
make up
```

Then:

- Prometheus: http://127.0.0.1:9090
- Alertmanager: http://127.0.0.1:9093
- Grafana: http://127.0.0.1:3000 (admin / admin, local only)

To see an alert fire, make the app fail more:

```
curl -X POST "http://127.0.0.1:8000/config?error_rate=0.6"
```

Send some traffic to http://127.0.0.1:8000/work while it's raised. After a couple of minutes two alerts fire: `HighErrorRatio` (warning) and `ErrorBudgetBurnFast` (critical). The app prints each one it gets from Alertmanager, as lines like `ALERT FIRING: ErrorBudgetBurnFast (critical) - ...` (`docker compose logs demo-app`).

You may see the warning first, because the critical alert also needs the 1 hour error ratio to climb. Once the critical one is firing, the inhibit rule mutes the warning for the same job, so after that only the critical alert comes through. Set `error_rate=0` to resolve them.

`make down` removes everything.

## How the alerts are built

The error-budget alert is the one I'd explain first. It assumes a 99.9% target, so the budget is 0.001. `ErrorBudgetBurnFast` fires when errors are running at 14.4 times that budget over both the last 5 minutes and the last hour. Checking two windows keeps a short blip from paging anyone, and still catches a real outage quickly.

Every alert has a summary and a runbook note, so whoever gets paged knows where to start.

## How it's tested

The alert rules have unit tests in `prometheus/tests/alerts_test.yml`. They feed in fake time series and check which alerts fire and what they say. Run them with `make test`. To check the Prometheus, Alertmanager, compose and dashboard files without starting the stack, run `make check` (it needs Docker and `jq`; CI runs the same checks).

CI (`.github/workflows/ci.yml`) does this on every push:

1. `promtool check config` and `promtool test rules`
2. `amtool check-config`, then `amtool config routes test` to confirm critical and warning alerts reach the webhook
3. Validates the Grafana dashboard JSON and the compose file
4. Lints the Dockerfile with hadolint and scans the repo with Trivy
5. Starts the whole stack, then `scripts/smoke.sh` checks that every target is up, the rules are loaded, the dashboard exists, that Grafana can query Prometheus, and that raising the error rate really moves the error-ratio metric

## If something doesn't work

- `make up` fails with "port is already allocated": something else on your machine is using 3000, 8000, 9090, 9093 or 9100. Stop it, or change the left-hand port in `docker-compose.yml`. Everything is bound to 127.0.0.1 only.
- Grafana shows no data right after start: give Prometheus about a minute to scrape. Open http://127.0.0.1:9090/targets and check that every target says UP.
- The alert never fires: it needs traffic as well as errors. Make some requests to http://127.0.0.1:8000/work while the error rate is raised, and wait a couple of minutes.
- `make smoke` fails straight away: it expects the stack to be running already, so run `make up` first. If it fails halfway, it still sets the error rate back to 0 on the way out.
- Want a clean start: `make down` removes the containers, and Prometheus keeps no data between runs (see "What I'd do next"), so the next `make up` starts fresh.

## Limits

- Single node, no persistent storage, no auth beyond Grafana's default login. Ports are bound to localhost on purpose.
- The webhook receiver just prints alerts. In a real setup it would be Slack, PagerDuty or similar.
- Thresholds are tuned for the demo app, not for any real traffic.

## What I'd do next

- Swap the webhook for a real receiver (Slack or similar) and keep its token out of the repo.
- Give Prometheus a volume so data survives `make down`, and say in the README what that costs.

## License

MIT
