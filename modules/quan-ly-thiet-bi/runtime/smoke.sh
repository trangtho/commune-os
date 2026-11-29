#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
# Demo tenant only. Publish through real MQTT, assert verified Parquet and dedup after archival.
set -eu
COMPOSE=${COMPOSE:-docker compose}
compose() { $COMPOSE -f docker-compose.yml -f modules/quan-ly-thiet-bi/docker-compose.yml "$@"; }
ID=$(python3 -c 'import uuid; print(uuid.uuid4())')
HOT=$(compose exec -T iot-worker python service.py hot-days)
[ "$HOT" -lt 365 ] || { echo 'Smoke needs IOT_HOT_DAYS < 365'; exit 1; }
compose run --rm --no-deps iot-simulator python simulator.py probe --days "$((HOT+1))" --event-id "$ID"
verify() { compose exec -T iot-worker python service.py verify-event "$ID"; }
passed() { python3 -c 'import json,sys; d=json.load(sys.stdin);sys.exit(0 if d["hot"]==0 and d["cold"]==1 else 1)'; }
for n in $(seq 1 30); do
  if result=$(verify) && echo "$result" | passed; then
    echo "$result"; break
  fi
  if [ "$n" = 30 ]; then echo 'FAIL: event did not archive'; exit 1; fi
  sleep 5
done
compose run --rm --no-deps iot-simulator python simulator.py probe --days "$((HOT+1))" --event-id "$ID"
sleep 8
result=$(verify); echo "$result"; echo "$result" | passed
compose exec -T iot-worker python service.py verify-archives
compose exec -T iot-worker python service.py history | python3 -c 'import json,sys;d=json.load(sys.stdin);assert d["matched_rows"]>=1 and d["groups"]'
printf 'PASS: MQTT → PostgreSQL → verified Parquet → DuckDB; replay did not duplicate event\n'
