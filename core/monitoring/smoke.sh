#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
set -eu
COMPOSE=${COMPOSE:-docker compose}
compose() { $COMPOSE --profile monitoring "$@"; }
# Truy vấn trong mạng Docker, chờ scrape của mọi nguồn bắt buộc.
query_up() {
  compose exec -T admin node -e '
    const url = new URL("http://prometheus:9090/api/v1/query");
    url.searchParams.set("query", process.argv[1]);
    fetch(url).then(r=>r.json()).then(j=>{
      if (!j.data?.result?.some(r=>r.value[1]==="1")) process.exit(1);
    }).catch(()=>process.exit(1));' "$1"
}
wait_metric() {
  for n in $(seq 1 30); do
    if query_up "$1"; then return 0; fi
    sleep 5
  done
  echo "Không thu được metric: $1" >&2
  return 1
}
wait_metric 'pg_up'
wait_metric 'up{job="apisix"}'
wait_metric 'up{job="keycloak"}'
if [ "${MONITORING_EXPECT_IOT:-0}" = 1 ]; then
  wait_metric 'communeos_iot_mqtt_connected'
fi
port=$(sed -n 's/^GRAFANA_PORT=//p' .env | tail -1); port=${port:-3300}
pass=$(sed -n 's/^GRAFANA_ADMIN_PASSWORD=//p' .env | tail -1)
[ -n "$pass" ]
for uid in infrastructure gateway database it-ot lifecycle; do
  curl -fsS --retry 10 --retry-connrefused -u "monitoring-admin:$pass" "http://127.0.0.1:$port/api/dashboards/uid/communeos-$uid" >/dev/null
done
status=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/api/dashboards/uid/communeos-infrastructure")
[ "$status" = 401 ] || [ "$status" = 403 ]
echo 'PASS: real metrics, Grafana dashboards provisioned, anonymous access denied'
