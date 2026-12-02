#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# make e2e-citizen: Linux chạy ảnh Playwright, macOS/WSL chạy Playwright local (cài npm ci và browser trước).
# Cần stack đang chạy (make up) và dữ liệu mẫu (make demo).
# Kiểm thử tạo dữ liệu thật trên tài khoản congdan.demo (yêu cầu hỗ trợ, nhóm hồ sơ...): chỉ chạy trên máy thử.
# Tham số chuyển cho playwright test, ví dụ: sh apps/citizen/e2e/run.sh rag-assistant
# Kết quả khi lỗi (ảnh chụp, trace): apps/citizen/test-results/
set -eu
APP="$(cd "$(dirname "$0")/.." && pwd)"
VERSION=$(sed -n '/"node_modules\/@playwright\/test": {/{n;s/.*"version": "\([^"]*\)".*/\1/p;q}' "$APP/package-lock.json")
[ -n "$VERSION" ] || { echo "Không đọc được phiên bản @playwright/test trong package-lock.json"; exit 1; }
BASE_URL="${E2E_BASE_URL:-http://localhost:${CITIZEN_PORT:-3000}}"
# Docker host networking is native only on Linux. On Desktop/WSL use the host's browsers,
# so localhost remains the original trusted portal origin; no change to CSRF or cookie policy.
MODE=${E2E_MODE:-auto}
if [ "$MODE" = auto ]; then
  MODE=docker
  if [ "$(uname -s)" != Linux ] || grep -qi microsoft /proc/version 2>/dev/null; then MODE=local; fi
fi
export E2E_BASE_URL="$BASE_URL"
export E2E_PASSWORD="${E2E_PASSWORD:-${DEMO_PASSWORD:-Demo@2026!}}"
if [ "$MODE" = local ]; then
  cd "$APP"
  [ -f node_modules/@playwright/test/package.json ] || {
    echo 'Thiếu Playwright: cd apps/citizen && npm ci && npx playwright install'; exit 1;
  }
  exec npm run test:e2e -- "$@"
fi
[ "$MODE" = docker ] || { echo 'E2E_MODE phải là auto, local hoặc docker'; exit 1; }
NETWORK=${E2E_DOCKER_NETWORK:-host}
if [ "$NETWORK" != host ] && [ -z "${E2E_BASE_URL_OVERRIDE:-}" ]; then
  echo 'Mạng Docker riêng: đặt E2E_BASE_URL_OVERRIDE đúng origin công khai có thể truy cập từ container.'; exit 1
fi
BASE_URL=${E2E_BASE_URL_OVERRIDE:-$BASE_URL}
# Chạy bằng người dùng hiện tại để tệp kết quả không thuộc root; chỉ cài @playwright/test (spec không dùng gói khác).
exec docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -e E2E_BASE_URL="$BASE_URL" -e E2E_ADMIN_URL -e E2E_COMMUNE_URL -e E2E_SUPPLEMENT_CASE_ID -e E2E_COMPLETED_CASE_ID -e E2E_USERNAME -e E2E_PASSWORD="${E2E_PASSWORD:-${DEMO_PASSWORD:-Demo@2026!}}" \
  -v "$APP/e2e:/src/e2e:ro" -v "$APP/playwright.config.ts:/src/playwright.config.ts:ro" -v "$APP:/app" \
  "mcr.microsoft.com/playwright:v$VERSION-noble" sh -c '
    mkdir -p /tmp/w && cp -r /src/. /tmp/w && cd /tmp/w && echo "{\"type\":\"module\",\"private\":true}" > package.json &&
    npm install --silent --no-audit --no-fund "@playwright/test@'"$VERSION"'" >/dev/null &&
    npx playwright test --output=/app/test-results "$@"' playwright "$@"
