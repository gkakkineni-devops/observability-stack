# Changelog

Newest first. Dates are when the change landed on main.

## 2027-01

- Jan 1: `POST /alerts` on the demo app now answers 400 when the body isn't a JSON object. Before, bad input raised an error and dropped the connection. The smoke test checks it.

## 2026-12

- Dec 31: Prometheus now waits for the demo app's healthcheck to pass before it starts, so the first scrapes don't hit an app that is still booting.
- Dec 29: `make check` now also runs `docker compose config --quiet`, the compose file check CI already did, so a typo in `docker-compose.yml` shows up before pushing.
- Dec 23: Added a rule test that a short burst of errors after an hour of clean traffic does not fire `ErrorBudgetBurnFast`. The 5 minute ratio is over the threshold but the 1 hour ratio is not, and the alert needs both.
- Dec 22: Added a rule test that a target dropping for one minute and coming back does not fire `InstanceDown`, since the alert waits a full minute before it pages.
- Dec 18: When `HighErrorRatio` never fires, the smoke test now prints the current error ratio and the alerts Prometheus knows about before it fails, so a red run shows why.
- Dec 17: Added `make check`, which runs the same config checks CI does (`promtool check config`, `amtool check-config`, and the dashboard JSON) so a typo can be caught before pushing.
- Dec 14: Added a rule test for the quiet side of `DiskWillFillIn4Hours`: a big disk filling slowly, and tmpfs and overlay mounts filling fast, must not fire it.
- Dec 11: The README's "see an alert fire" steps now say that both `HighErrorRatio` and `ErrorBudgetBurnFast` fire, and that the inhibit rule then mutes the warning. Before, it only named the warning.
- Dec 7: The demo app image is now built on Python 3.14 (was 3.12).
- Dec 7: `POST /config` on the demo app now answers 400 to a value that isn't a number (including `nan` and `inf`) and changes nothing. Before, a typo dropped the connection, and `latency=nan` made every `/work` request crash. The smoke test checks it.
- Dec 5: Grafana is now 13.3.2 (was 11.3.0). The smoke test also runs a query through Grafana's Prometheus datasource, so a datasource that stops working after an upgrade gets caught, not just a missing dashboard.
- Dec 3: The demo app now uses prometheus-client 0.26.0 (was 0.21.0).
- Dec 1: CI now checks with `amtool config routes test` that critical and warning alerts both end up at the webhook receiver, so a routing mistake in the Alertmanager config gets caught.

## 2026-11

- Nov 30: Added a rule test for `HighLatencyP95`, the one alert that had none. It checks that slow requests fire it and fast ones don't.
- Nov 20: Renamed a smoke test step that claimed to check a low error ratio but only sends healthy traffic.
- Nov 19: The smoke test now expects at least 10 loaded rules (6 alerts and 4 recording rules), so a rule that stops loading gets caught.

- Nov 16: README got an "If something doesn't work" section.
- Nov 16: The smoke test now always resets the demo app's error rate and stops its traffic loop, even when a check fails.
- Nov 13: README got a "What I'd do next" section.
- Nov 11: README got a "How it fits together" diagram.
- Nov 10: README got a CI status badge.
- Nov 8: Added the `HighMemoryUsage` alert (memory above 90% for 10 minutes) and a fifth rule test for it.
- Nov 7: Grafana dashboard got an "Alerts firing" stat panel next to "Targets up".
- Nov 6: node-exporter moved from v1.8.2 to v1.12.1.
- Nov 5: CI now uses actions/checkout v7.
- Nov 3: Alertmanager moved from v0.27.0 to v0.34.2.

## 2026-10

- Oct 31: Prometheus moved from v2.55.1 to v3.13.5 (the 3.13 LTS line).
- Oct 26: Dependabot now watches the base image and the workflow actions.
- Oct 15: The smoke test now waits for the alert to fire and reach Alertmanager.
- Oct 15: First version: Prometheus, Alertmanager, Grafana, a small demo app, alert rules with promtool tests, and CI.
