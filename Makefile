.PHONY: up down check test smoke logs

up:        ## start everything
	docker compose up -d --build

down:      ## stop and remove everything
	docker compose down -v

check:     ## check the Prometheus, Alertmanager, compose and Grafana files without starting anything
	docker run --rm -v "$$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool \
	  prom/prometheus:v3.13.5 check config /etc/prometheus/prometheus.yml
	docker run --rm -v "$$PWD/alertmanager:/etc/alertmanager:ro" --entrypoint amtool \
	  prom/alertmanager:v0.34.2 check-config /etc/alertmanager/alertmanager.yml
	jq empty grafana/dashboards/*.json
	docker compose config --quiet

test:      ## unit-test the alert rules (needs the prom/prometheus image)
	docker run --rm -v "$$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool \
	  prom/prometheus:v3.13.5 test rules /etc/prometheus/tests/alerts_test.yml

smoke:     ## check the running stack end to end
	./scripts/smoke.sh

logs:
	docker compose logs -f --tail=50
