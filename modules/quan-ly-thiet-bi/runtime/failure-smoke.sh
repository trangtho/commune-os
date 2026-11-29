#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
# Demo tenant only: storage failure must not delete the source row; restore and verify retry.
set -eu
COMPOSE=${COMPOSE:-docker compose}
compose() { $COMPOSE -f docker-compose.yml -f modules/quan-ly-thiet-bi/docker-compose.yml "$@"; }
ID=$(python3 -c 'import uuid; print(uuid.uuid4())')
HOT=$(compose exec -T iot-worker python service.py hot-days)
[ "$HOT" -lt 365 ]
trap 'compose start iot-cold-storage >/dev/null || true' EXIT
compose stop iot-cold-storage
compose run --rm --no-deps iot-simulator python simulator.py probe --days "$((HOT+1))" --event-id "$ID"
for n in $(seq 1 30); do
  result=$(compose exec -T iot-worker python service.py verify-event "$ID")
  if echo "$result" | python3 -c 'import sys,json;d=json.load(sys.stdin);sys.exit(0 if d["hot"]==1 and d["cold"]==0 else 1)'; then break; fi
  [ "$n" != 30 ] || exit 1
  sleep 2
done
# Explicit attempt can fail due to storage or another active archive worker; source still must survive.
compose exec -T iot-worker python service.py archive || true
sleep 20
compose exec -T iot-worker python service.py verify-event "$ID" | python3 -c 'import sys,json;d=json.load(sys.stdin);assert d["hot"]==1 and d["cold"]==0'
compose start iot-cold-storage
for n in $(seq 1 60); do
  if result=$(compose exec -T iot-worker python service.py verify-event "$ID") && echo "$result" | python3 -c 'import sys,json;d=json.load(sys.stdin);sys.exit(0 if d["hot"]==0 and d["cold"]==1 else 1)'; then echo 'PASS: source survived storage outage and archive retried'; exit 0; fi
  sleep 5
done
exit 1
