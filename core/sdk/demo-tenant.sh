#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Tạo đơn vị mẫu dùng một gói, kèm lãnh đạo và nhân viên, qua API của lõi (dịch vụ tài khoản, Keycloak), như khi quản
# trị tạo đơn vị trong bảng quản trị. Dùng trong modules/<gói>/demo.sh (make demo). Chạy lại được: tài khoản đã có thì
# dùng lại. Mật khẩu DEMO_PASSWORD (mặc định Demo@2026!). Chỉ dùng trên máy thử, không dùng trên máy chủ thật.
#
#   sh core/sdk/demo-tenant.sh <gói> <mã đơn vị> "<tên đơn vị>" <lãnh đạo> [nhân viên[:vai trò của gói] ...]
#   ví dụ: sh core/sdk/demo-tenant.sh doanh-nghiep cong-ty-a "Công ty A" giamdoc.cong-ty-a nhanvien.cong-ty-a \
#            truongphong.cong-ty-a:doanh-nghiep:truong-phong
set -u
[ $# -ge 4 ] || { sed -n '9,11p' "$0"; exit 2; }
MOD=$1; CODE=$2; NAME=$3; LEADER=$4; shift 4
KC="${KEYCLOAK_URL:-http://localhost:8080}"
GW="${GATEWAY_URL:-http://localhost:${GATEWAY_PORT:-9080}}"
PASS="${DEMO_PASSWORD:-Demo@2026!}"
from_env() { sed -n "s/^$1=//p" .env 2>/dev/null | tail -1; }
ADMIN_USER="${COMMUNEOS_ADMIN_USERNAME:-$(from_env COMMUNEOS_ADMIN_USERNAME)}"
ADMIN_PASS="${COMMUNEOS_ADMIN_PASSWORD:-$(from_env COMMUNEOS_ADMIN_PASSWORD)}"

json() { python3 -c "import json,sys
try:
  d=json.load(sys.stdin); print($1)
except Exception: print('')"; }
token() {
  curl -s -X POST "$KC/realms/communeos/protocol/openid-connect/token" -d grant_type=password -d client_id=commune-app \
    --data-urlencode username="$1" --data-urlencode password="$2" | json 'd.get("access_token","")'
}
call() { # call <GET|POST|PUT> <token|-> <đường dẫn> [json] → nội dung
  auth=""; [ "$2" != "-" ] && auth="Authorization: Bearer $2"
  if [ -n "${4:-}" ]; then curl -s -X "$1" -H "$auth" -H 'Content-Type: application/json' -d "$4" "$GW$3"
  else curl -s -X "$1" -H "$auth" "$GW$3"; fi
}
first_password() {
  [ -n "$2" ] && call POST - /accounts/first-password \
    "{\"username\":\"$1\",\"currentPassword\":\"$2\",\"newPassword\":\"$PASS\"}" >/dev/null
}

QT=$(token "$ADMIN_USER" "$ADMIN_PASS")
[ -n "$QT" ] || { echo "Không đăng nhập được tài khoản quản trị trong .env (COMMUNEOS_ADMIN_USERNAME)."; exit 1; }
LG=$(token "$LEADER" "$PASS")
if [ -z "$LG" ]; then
  r=$(call POST "$QT" /accounts/tenants "{\"code\":\"$CODE\",\"name\":\"$NAME\",\"modules\":[\"$MOD\"],\"leaderUsername\":\"$LEADER\",\"leaderFullName\":\"Lãnh đạo $NAME\"}")
  first_password "$LEADER" "$(echo "$r" | json 'd.get("leader",{}).get("temporaryPassword","")')"
  LG=$(token "$LEADER" "$PASS")
fi
[ -n "$LG" ] || { echo "Không tạo được đơn vị $CODE: $(echo "${r:-}" | head -c 300) (gói $MOD có trong COMMUNEOS_MODULES? tài khoản $LEADER đã có với mật khẩu khác?)"; exit 1; }
call POST "$QT" /rest/rpc/set_tenant_module "{\"tenant_code\":\"$CODE\",\"module\":\"$MOD\",\"enabled\":true}" >/dev/null

staff_list="$LEADER (lãnh đạo)"
for spec in "$@"; do
  user=${spec%%:*}; role=''
  [ "$user" != "$spec" ] && role=${spec#*:}
  if [ -z "$(token "$user" "$PASS")" ]; then
    r=$(call POST "$LG" /accounts/staff "{\"username\":\"$user\",\"firstName\":\"$user\",\"lastName\":\"$NAME\"}")
    first_password "$user" "$(echo "$r" | json 'd.get("temporaryPassword","")')"
    [ -n "$(token "$user" "$PASS")" ] || { echo "Không tạo được tài khoản $user: $(echo "$r" | head -c 300)"; exit 1; }
  fi
  if [ -n "$role" ]; then
    id=$(call GET "$LG" /accounts/staff | json "next(u['id'] for u in d if u['username']=='$user')")
    call PUT "$LG" "/accounts/staff/$id/roles" "{\"roles\":[\"$role\"]}" | grep -q '"message"' &&
      { echo "Không gán được vai trò $role cho $user"; exit 1; }
    staff_list="$staff_list, $user ($role)"
  else
    staff_list="$staff_list, $user"
  fi
done
echo "Đơn vị mẫu $CODE ($NAME) dùng gói $MOD: $staff_list; mật khẩu DEMO_PASSWORD."
