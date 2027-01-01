#!/usr/bin/env bash
# Starts nothing itself. Run it after `docker compose up -d --build`.
# It checks that every piece is up and that an error spike shows up in the metrics.
set -euo pipefail

PROM=${PROM:-http://127.0.0.1:9090}
GRAFANA=${GRAFANA:-http://127.0.0.1:3000}
APP=${APP:-http://127.0.0.1:8000}
AM=${AM:-http://127.0.0.1:9093}

TRAFFIC=""
# Runs on every exit, so a failed check never leaves the app throwing errors
# or a traffic loop running in the background.
cleanup() {
  [ -n "$TRAFFIC" ] && kill "$TRAFFIC" 2>/dev/null || true
  curl -fsS -X POST "$APP/config?error_rate=0" >/dev/null 2>&1 || true
}
trap cleanup EXIT

say() { printf '\n== %s\n' "$*"; }
wait_for() { # name, command...
  local name=$1; shift
  for _ in $(seq 1 60); do
    if "$@" >/dev/null 2>&1; then echo "ok: $name"; return 0; fi
    sleep 2
  done
  echo "FAILED: $name did not become ready" >&2
  return 1
}

say "Waiting for the services"
wait_for "prometheus"   curl -fsS "$PROM/-/ready"
wait_for "alertmanager" curl -fsS "$AM/-/ready"
wait_for "grafana"      curl -fsS "$GRAFANA/api/health"
wait_for "demo-app"     curl -fsS "$APP/healthz"

say "Every scrape target is up"
wait_for "all targets healthy" \
  bash -c "curl -fsS $PROM/api/v1/targets | jq -e '[.data.activeTargets[].health] | length > 0 and all(. == \"up\")'"

say "Rules are loaded and healthy"
curl -fsS "$PROM/api/v1/rules" | jq -e '
  [.data.groups[].rules[]] | length >= 10 and all(.health == "ok")'

say "Grafana has the provisioned dashboard"
curl -fsS -u admin:admin "$GRAFANA/api/search?query=Service" | jq -e 'map(.title) | index("Service overview") != null'

say "Grafana can query Prometheus"
wait_for "query through the Grafana datasource" \
  bash -c "curl -fsS -u admin:admin -H 'Content-Type: application/json' $GRAFANA/api/ds/query -d '{\"queries\":[{\"refId\":\"A\",\"datasource\":{\"uid\":\"prometheus\"},\"expr\":\"up\",\"instant\":true}],\"from\":\"now-5m\",\"to\":\"now\"}' | jq -e '.results.A.frames[0].data.values[0] | length > 0'"

say "A bad setting is rejected"
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$APP/config?error_rate=lots")
[ "$code" = 400 ] || { echo "FAILED: expected 400 for a bad error_rate, got $code" >&2; exit 1; }
echo "ok: got 400"

say "A broken alert body is rejected"
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST --data 'not json' "$APP/alerts")
[ "$code" = 400 ] || { echo "FAILED: expected 400 for a body that isn't JSON, got $code" >&2; exit 1; }
echo "ok: got 400"

say "Send some healthy traffic first"
for _ in $(seq 1 100); do curl -s -o /dev/null "$APP/work"; done

say "Break the service on purpose: 60% errors"
curl -fsS -X POST "$APP/config?error_rate=0.6" | jq .
for _ in $(seq 1 300); do curl -s -o /dev/null "$APP/work"; done

say "The error ratio shows up in Prometheus"
wait_for "error ratio above 10%" \
  bash -c "curl -fsS --data-urlencode 'query=job:http_errors:ratio_rate5m{job=\"demo-app\"}' $PROM/api/v1/query | jq -e '.data.result[0].value[1] | tonumber > 0.1'"

say "The alert fires in Prometheus and reaches Alertmanager"
# Keep sending traffic, or the 5 minute rate goes flat and the alert clears.
( while true; do curl -s -o /dev/null "$APP/work"; sleep 0.1; done ) &
TRAFFIC=$!
fired=""
for _ in $(seq 1 150); do
  if curl -fsS "$PROM/api/v1/alerts" | jq -e '[.data.alerts[] | select(.labels.alertname=="HighErrorRatio" and .state=="firing")] | length > 0' >/dev/null; then
    fired=yes; break
  fi
  sleep 2
done
if [ -z "$fired" ]; then
  echo "FAILED: HighErrorRatio never fired in Prometheus" >&2
  # Show what Prometheus saw, so a red run says why without a rerun.
  echo "error ratio now:" >&2
  curl -fsS --data-urlencode 'query=job:http_errors:ratio_rate5m{job="demo-app"}' "$PROM/api/v1/query" | jq -c '.data.result' >&2 || true
  echo "alerts Prometheus knows about:" >&2
  curl -fsS "$PROM/api/v1/alerts" | jq -c '[.data.alerts[] | {alertname: .labels.alertname, state}]' >&2 || true
  exit 1
fi
echo "ok: HighErrorRatio is firing in Prometheus"
wait_for "alert delivered to Alertmanager" \
  bash -c "curl -fsS $AM/api/v2/alerts | jq -e '[.[] | select(.labels.alertname==\"HighErrorRatio\")] | length > 0'"

say "Put it back"
cleanup
echo
echo "Smoke test passed"
