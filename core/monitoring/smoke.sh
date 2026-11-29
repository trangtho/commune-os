#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
set -eu
COMPOSE=${COMPOSE:-docker compose}
compose() { $COMPOSE -f docker-compose.yml -f core/monitoring/docker-compose.yml "$@"; }
# Run inside admin (internal DNS; no public Prometheus port). Verify the exporter can access pg_monitor.
for n in $(seq 1 30); do
 if compose exec -T admin node -e 'fetch("http://prometheus:9090/api/v1/query?query=pg_up").then(r=>r.json()).then(j=>{if(!j.data?.result?.some(r=>r.value[1]==="1"))process.exit(1)}).catch(()=>process.exit(1))'; then break; fi
 [ "$n" != 30 ] || exit 1
 sleep 5
done
compose exec -T admin node -e 'fetch("http://prometheus:9090/api/v1/query?query=up%7Bjob%3D%22apisix%22%7D").then(r=>r.json()).then(j=>{if(!j.data?.result?.some(r=>r.value[1]==="1"))process.exit(1)})'
compose exec -T admin node -e 'fetch("http://prometheus:9090/api/v1/query?query=communeos_iot_mqtt_connected").then(r=>r.json()).then(j=>{if(!j.data?.result?.some(r=>r.value[1]==="1"))process.exit(1)})'
port=$(sed -n 's/^GRAFANA_PORT=//p' .env | tail -1); port=${port:-3300}
pass=$(sed -n 's/^GRAFANA_ADMIN_PASSWORD=//p' .env | tail -1)
[ -n "$pass" ]
for uid in infrastructure gateway database it-ot lifecycle; do
  curl -fsS --retry 10 --retry-connrefused -u "monitoring-admin:$pass" "http://127.0.0.1:$port/api/dashboards/uid/communeos-$uid" >/dev/null
done
status=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/api/dashboards/uid/communeos-infrastructure")
[ "$status" = 401 ] || [ "$status" = 403 ]
echo 'PASS: real metrics, Grafana dashboards provisioned, anonymous access denied'
