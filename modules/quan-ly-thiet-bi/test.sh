#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Kiểm thử gói "quan-ly-thiet-bi" qua cổng API của lõi (Keycloak → APISIX → orchestrator → Flowable → PostgREST → PostgreSQL).
# Cần: gói có trong COMMUNEOS_MODULES và đã make up; curl, python3. Chạy: sh modules/quan-ly-thiet-bi/test.sh
# Lần đầu tạo đơn vị quan-ly-thiet-bi-thu, lãnh đạo lanhdao.quan-ly-thiet-bi-thu, nhân viên nhanvien.quan-ly-thiet-bi-thu qua API của lõi
# (mật khẩu DEMO_PASSWORD, mặc định Demo@2026!); các lần sau dùng lại. Không chạy trên máy chủ thật.
set -u
env_port=$(sed -n "s/^GATEWAY_PORT=//p" .env 2>/dev/null | tail -1)
GW="${GATEWAY_URL:-http://localhost:${GATEWAY_PORT:-${env_port:-9080}}}"
export GATEWAY_URL="$GW"
MOD=quan-ly-thiet-bi; CODE=quan-ly-thiet-bi-thu
FAIL=0
ok()   { echo "  ĐẠT  $1"; }
fail() { echo "  LỖI  $1"; FAIL=1; }
jfield() { python3 -c "import json,sys
try:
  d=json.load(sys.stdin); d=d[0] if isinstance(d,list) and d else d; print(d.get('$1') or '')
except Exception: print('')"; }
call() { # call <GET|POST> <token|-> <đường dẫn> [json] → "mã HTTP<TAB>nội dung"
  auth=""; [ "$2" != "-" ] && auth="Authorization: Bearer $2"
  if [ -n "${4:-}" ]; then curl -sS --max-time 20 -w '\t%{http_code}' -X "$1" -H "$auth" -H 'Content-Type: application/json' -d "$4" "$GW$3"
  else curl -sS --max-time 20 -w '\t%{http_code}' -X "$1" -H "$auth" "$GW$3"; fi |
    python3 -c 'import sys; b,_,c=sys.stdin.read().rpartition("\t"); print(c+"\t"+b)'
}
code_of() { printf '%s\n' "$1" | cut -f1; }
body_of() { printf '%s\n' "$1" | cut -f2-; }
echo "Kiểm thử gói $MOD ($GW)"

# 1. Tái sử dụng tenant/tài khoản demo hoặc tạo phần còn thiếu qua API lõi.
# Không ghi token/mật khẩu ra Terminal; chỉ reset khi người chạy cho phép.
credentials=$(python3 modules/quan-ly-thiet-bi/runtime/demo_accounts.py) || { echo "KẾT QUẢ: CÓ LỖI"; exit 1; }
QT=$(printf '%s' "$credentials" | jfield admin)
LG=$(printf '%s' "$credentials" | jfield leader)
NV=$(printf '%s' "$credentials" | jfield staff)
unset credentials
[ -n "$QT" ] && [ -n "$LG" ] && [ -n "$NV" ] || { echo 'LỖI: Thiếu token demo.'; exit 1; }
ok "Đơn vị $CODE dùng gói $MOD, lãnh đạo và nhân viên đã xác thực qua API lõi"

# 2. Nhân viên gửi đề nghị (API dữ liệu /rest, RLS theo đơn vị).
r=$(call POST "$NV" /rest/rpc/quan_ly_thiet_bi_item_create '{"title":"Đề nghị thử nghiệm","detail":"Do test.sh tạo"}')
ID=$(body_of "$r" | jfield id)
[ "$(code_of "$r")" = "200" ] && [ -n "$ID" ] && ok "Nhân viên gửi đề nghị qua /rest/rpc/quan_ly_thiet_bi_item_create ($ID)" || fail "Gửi đề nghị: $(code_of "$r") $(body_of "$r")"

# 3. Quy trình BPMN của gói chạy trên dịch vụ điều phối của lõi.
acts=$(body_of "$(call GET "$NV" "/workflow/$MOD/$ID/actions")" | python3 -c 'import json,sys
try: d=json.load(sys.stdin); print(d.get("step"), ",".join(sorted(d.get("actions",[]))))
except Exception: print("")')
[ "$acts" = "Cán bộ tiếp nhận acknowledged,rejected" ] && ok "Sơ đồ BPMN trả đúng bước và các nhánh" || fail "GET /workflow/$MOD/<mã>/actions: '$acts'"

# 4. Tệp đính kèm qua dịch vụ tệp của lõi.
c=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer $NV" -H 'Content-Type: application/pdf' \
  --data-binary '%PDF-1.4 tep thu' "$GW/files/$MOD/$ID/attachments")
[ "$c" = "201" ] && ok "Đính kèm tệp qua /files/$MOD/<mã>/attachments" || fail "Đính kèm tệp trả $c"

# 5. Role checks and direct RPC bypass. Leader cannot acknowledge; officer cannot assign.
c1=$(code_of "$(call POST "$LG" "/workflow/$MOD/$ID/actions" '{"action":"acknowledged"}')")
# Tạo JSON riêng và chỉ gọi RPC một lần, tránh lồng escape trong command substitution.
direct_payload=$(python3 -c 'import json,sys; print(json.dumps({"item_id":sys.argv[1],"status":"acknowledged"}))' "$ID") || exit 1
r_direct=$(call POST "$LG" /rest/rpc/quan_ly_thiet_bi_item_status "$direct_payload")
c2=$(code_of "$r_direct")
direct_state=$(body_of "$r_direct" | jfield code)
[ "$c1" = "403" ] && [ "$c2" = "403" ] && [ "$direct_state" = "42501" ] && ok "Phân quyền và chống bypass" || fail "Leader acknowledge $c1, direct $c2 (SQLSTATE ${direct_state:-khong-co})"
r=$(call POST "$NV" "/workflow/$MOD/$ID/actions" '{"action":"acknowledged","expectedStatus":"submitted"}')
[ "$(code_of "$r")" = "200" ] && ok "Cán bộ tiếp nhận" || fail "Tiếp nhận: $r"
c=$(code_of "$(call POST "$NV" "/workflow/$MOD/$ID/actions" '{"action":"assigned"}')")
[ "$c" = "403" ] && ok "Cán bộ không tự phân công" || fail "Cán bộ phân công: $c"
r=$(call POST "$LG" "/workflow/$MOD/$ID/actions" '{"action":"assigned","expectedStatus":"acknowledged"}')
[ "$(code_of "$r")" = "200" ] && ok "Lãnh đạo phân công" || fail "Phân công: $r"
c=$(code_of "$(call POST "$NV" "/workflow/$MOD/$ID/actions" '{"action":"resolved"}')")
[ "$c" = "400" ] && ok "Bắt buộc ghi kết quả khắc phục" || fail "Thiếu ghi chú: $c"
r=$(call POST "$NV" "/workflow/$MOD/$ID/actions" '{"action":"resolved","note":"Đã xử lý thử nghiệm","expectedStatus":"assigned"}')
[ "$(code_of "$r")" = "200" ] && ok "Cán bộ báo cáo khắc phục" || fail "Khắc phục: $r"
# 6. Leader verification, require rejection reason, forbid repeated approval.
c1=$(code_of "$(call POST "$LG" "/workflow/$MOD/$ID/actions" '{"action":"rejected"}')")
r=$(call POST "$LG" "/workflow/$MOD/$ID/actions" '{"action":"approved","expectedStatus":"resolved"}')
c3=$(code_of "$(call POST "$LG" "/workflow/$MOD/$ID/actions" '{"action":"approved"}')")
[ "$c1" = "400" ] && [ "$(code_of "$r")" = "200" ] && [ "$(body_of "$r" | jfield status)" = "approved" ] && [ "$c3" = "409" ] && ok "Lãnh đạo xác minh" || fail "Xác minh: $c1 $r $c3"

# 7. Sổ ghi nhận của lõi ghi đủ các bước.
steps=$(body_of "$(call GET "$LG" "/rest/ledger?ref_id=eq.$ID&select=action&order=seq")" | python3 -c 'import json,sys
try: print(",".join(r["action"] for r in json.load(sys.stdin)))
except Exception: print("")')
[ "$steps" = "submitted,attachment,acknowledged,assigned,resolved,approved" ] && ok "Sổ ghi nhận ghi đủ: gửi, đính kèm, duyệt" || fail "Sổ ghi nhận: '$steps'"

# 8. Tắt gói cho đơn vị thì không thấy, không gửi được; bật lại thấy lại.
call POST "$QT" /rest/rpc/set_tenant_module "{\"tenant_code\":\"$CODE\",\"module\":\"$MOD\",\"enabled\":false}" >/dev/null
n=$(body_of "$(call GET "$LG" "/rest/quan_ly_thiet_bi_items?select=id")" | python3 -c 'import json,sys
try: print(len(json.load(sys.stdin)))
except Exception: print("LOI")')
c=$(code_of "$(call POST "$NV" /rest/rpc/quan_ly_thiet_bi_item_create '{"title":"Khi đã tắt gói"}')")
call POST "$QT" /rest/rpc/set_tenant_module "{\"tenant_code\":\"$CODE\",\"module\":\"$MOD\",\"enabled\":true}" >/dev/null
[ "$n" = "0" ] && [ "$c" = "403" ] && ok "Tắt gói cho đơn vị: không thấy đề nghị, không gửi được (403)" || fail "Tắt gói: thấy $n đề nghị, gửi trả $c"

[ "$FAIL" = "0" ] || { echo "KẾT QUẢ: CÓ LỖI"; exit 1; }
if [ "${IOT_WITH_XA:-0}" = 1 ]; then
  r=$(call POST "$QT" /rest/rpc/set_tenant_module "{\"tenant_code\":\"$CODE\",\"module\":\"xa\",\"enabled\":true}")
  [ "$(code_of "$r")" = 200 ] || { echo 'LỖI: Cần cài gói xa để dùng Kênh cán bộ xã.'; exit 1; }
  r=$(call POST "$NV" /rest/rpc/my_modules '{}')
  [ "$(code_of "$r")" = 200 ] && body_of "$r" | python3 -c 'import json,sys; assert {"xa","quan-ly-thiet-bi"}.issubset(json.load(sys.stdin))' || exit 1
  ok "Đơn vị thử đã bật cả xa và $MOD cho giao diện cán bộ xã"
fi
echo "KẾT QUẢ: ĐẠT"
