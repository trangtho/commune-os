#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
set -eu
case "$IOT_TENANT" in ''|*[!a-z0-9-]*) exit 1;; esac
[ "${#IOT_SIM_PASSWORD}" -ge 32 ] && [ "${#IOT_INGEST_PASSWORD}" -ge 32 ]
mkdir -p /mosquitto/data /tmp/iot-config
umask 077
# Passwords are passed to a local bootstrap tool only; never logged.
mosquitto_passwd -b -c /tmp/iot-config/passwd simulator "$IOT_SIM_PASSWORD"
mosquitto_passwd -b /tmp/iot-config/passwd ingestion "$IOT_INGEST_PASSWORD"
printf 'user simulator\ntopic write communeos/%s/telemetry\ntopic write communeos/%s/health\nuser ingestion\ntopic read communeos/%s/telemetry\n' "$IOT_TENANT" "$IOT_TENANT" "$IOT_TENANT" > /tmp/iot-config/acl
cat > /tmp/iot-config/mosquitto.conf <<EOF
listener 1883
allow_anonymous false
password_file /tmp/iot-config/passwd
acl_file /tmp/iot-config/acl
persistence true
persistence_location /mosquitto/data/
max_packet_size 8192
max_queued_messages 10000
EOF
chown -R mosquitto:mosquitto /tmp/iot-config /mosquitto/data
exec mosquitto -c /tmp/iot-config/mosquitto.conf
