#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
# Dedicated demo tenant only. Creates a unique virtual sensor and leaves an audit trail.
set -eu
GW=${GATEWAY_URL:-http://localhost:9080}
KC=${KEYCLOAK_URL:-http://localhost:8080}
PASS=${DEMO_PASSWORD:-Demo@2026!}
DEVICE=TEMP-SMOKE-$(python3 -c 'import uuid;print(uuid.uuid4().hex[:8].upper())')
token() { curl -fsS --max-time 15 -X POST "$KC/realms/communeos/protocol/openid-connect/token" -d grant_type=password -d client_id=commune-app --data-urlencode username="$1" --data-urlencode password="$PASS" | python3 -c 'import json,sys;print(json.load(sys.stdin)["access_token"])'; }
LEADER=$(token lanhdao.quan-ly-thiet-bi-thu)
STAFF=$(token nhanvien.quan-ly-thiet-bi-thu)
configure() {
  curl -fsS --max-time 15 -H "Authorization: Bearer $LEADER" -H 'Content-Type: application/json' -X POST "$GW/rest/rpc/iot_device_config" -d "{\"p_device\":\"$DEVICE\",\"p_kind\":\"temperature\",\"p_label\":\"CI sensor\",\"p_location\":\"Demo\",\"p_normal\":25,\"p_threshold\":35,\"p_manual\":$1,\"p_enabled\":$2,\"p_interval\":2,\"p_cooldown\":60}" >/dev/null
}
trap 'configure 25 false || true' EXIT
configure 40 true
snapshot() { curl -fsS --max-time 15 -H "Authorization: Bearer $LEADER" -H 'Content-Type: application/json' -X POST "$GW/rest/rpc/iot_snapshot" -d '{}'; }
ID=''
for n in $(seq 1 30); do
 ID=$(snapshot | python3 -c 'import sys,json;d=json.load(sys.stdin); print(next((i["id"] for i in d["incidents"] if i["device_id"]==sys.argv[1] and i["status"]=="submitted"),""))' "$DEVICE")
 [ -z "$ID" ] || break
 sleep 2
done
[ -n "$ID" ] || { echo 'FAIL: no incident from actual MQTT ingestion'; exit 1; }
# Allow the optional startup worker to create its instance first. Calls below still check DB roles.
sleep 20
action() {
  curl -sS --max-time 20 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -X POST "$GW/workflow/quan-ly-thiet-bi/$ID/actions" -d "{\"action\":\"$2\",\"expectedStatus\":\"$3\",\"note\":\"$4\"}"
}
[ "$(action "$STAFF" acknowledged submitted '')" = 200 ]
[ "$(action "$LEADER" assigned acknowledged '')" = 200 ]
[ "$(action "$STAFF" resolved assigned 'Simulated repair')" = 200 ]
[ "$(action "$LEADER" approved resolved '')" = 409 ] || { echo 'FAIL: approved while device still abnormal'; exit 1; }
configure 25 true
for n in $(seq 1 30); do
 if snapshot | python3 -c 'import json,sys;d=json.load(sys.stdin);sys.exit(0 if any(v["device_id"]==sys.argv[1] and v["connection_state"]=="online" and v["health_state"]=="normal" for v in d["inventory"]) else 1)' "$DEVICE"; then break; fi
 [ "$n" != 30 ] || exit 1
 sleep 2
done
[ "$(action "$LEADER" approved resolved '')" = 200 ]
echo 'PASS: MQTT incident -> staff acknowledgement -> leader assignment -> staff repair -> recovery gate -> leader approval'
