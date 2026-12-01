#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Tự phục hồi (make heal; GitOps gọi mỗi lần đồng bộ, 5 phút một lần): đưa các dịch vụ đang chạy về đúng trạng thái
# khai báo trong docker-compose.yml + .env (gồm COMPOSE_PROFILES).
#   - Dịch vụ thiếu container (bị xóa) hoặc đã dừng/chết → dựng lại (up -d --no-build --no-deps).
#   - Dịch vụ "unhealthy" (healthcheck lỗi liên tiếp; Docker chỉ tự khởi động lại khi tiến trình thoát) → restart.
# Dịch vụ chạy một lần (db-setup, identity-setup, rest-keys, monitor-db-setup, iot-db-setup, ai-models) bỏ qua.
# Mã thoát: 0 khi mọi dịch vụ bình thường hoặc đã phục hồi; 1 khi phục hồi lỗi.
set -u
COMPOSE="${COMPOSE:-docker compose}"
ONESHOT='^(db-setup|identity-setup|rest-keys|monitor-db-setup|iot-db-setup|ai-models)$'

services=$($COMPOSE config --services) || exit 1
status=$($COMPOSE ps -a --format '{{.Service}}|{{.State}}|{{.Health}}') || exit 1

start=''
restart=''
for svc in $services; do
  echo "$svc" | grep -Eq "$ONESHOT" && continue
  line=$(printf '%s\n' "$status" | awk -F'|' -v s="$svc" '$1 == s { print; exit }')
  state=$(echo "$line" | cut -d'|' -f2)
  health=$(echo "$line" | cut -d'|' -f3)
  case "$state" in
    '' | exited | dead | created) start="$start $svc" ;;
    running) [ "$health" = unhealthy ] && restart="$restart $svc" ;;
  esac
done

if [ -z "$start$restart" ]; then
  echo "Mọi dịch vụ đang chạy bình thường"
  exit 0
fi
rc=0
if [ -n "$start" ]; then
  echo "Dựng lại dịch vụ bị dừng hoặc mất:$start"
  # shellcheck disable=SC2086
  $COMPOSE up -d --no-build --no-deps $start || rc=1
fi
if [ -n "$restart" ]; then
  echo "Khởi động lại dịch vụ không đạt healthcheck:$restart"
  # shellcheck disable=SC2086
  $COMPOSE restart $restart || rc=1
fi
[ "$rc" = 0 ] && echo "Đã phục hồi:$start$restart" || echo "Phục hồi lỗi:$start$restart"
exit "$rc"
