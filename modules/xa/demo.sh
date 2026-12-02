#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Dữ liệu mẫu của gói xã (make demo chạy khi gói có trong COMMUNEOS_MODULES): danh mục thủ tục mở rộng, 2 xã mẫu, lãnh
# đạo, cán bộ, công dân (mật khẩu DEMO_PASSWORD, mặc định Demo@2026!) và hồ sơ mẫu. Chạy lại được.
set -eu
COMPOSE="${COMPOSE:-docker compose}"
$COMPOSE exec -T db sh -c 'psql -1 -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f -' \
  < modules/xa/demo/expanded-catalog.sql
$COMPOSE run --rm --no-deps -e DEMO_PASSWORD -v "$(pwd)/modules/xa/demo:/demo:ro" identity-setup node /demo/demo.mjs
$COMPOSE exec -T db sh -c 'psql -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < modules/xa/demo/demo-data.sql
