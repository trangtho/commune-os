#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Kiểm thử phần lõi dùng chung qua đường thật Keycloak → APISIX → PostgREST → PostgreSQL. Không dùng dữ liệu của
# gói nào, nên chạy được cả trên bản cài chỉ có lõi (COMMUNEOS_MODULES không có "xa"; CI chạy cách này).
# Cần: docker compose up đang chạy, curl, python3; tài khoản quản trị hệ thống và quản trị Keycloak trong .env.
set -u

KC="${KEYCLOAK_URL:-http://localhost:8080}"
GW="${GATEWAY_URL:-http://localhost:${GATEWAY_PORT:-9080}}"
COMPOSE="${COMPOSE:-docker compose}"
from_env() { sed -n "s/^$1=//p" .env 2>/dev/null | tail -1; }
ADMIN_USER="${COMMUNEOS_ADMIN_USERNAME:-$(from_env COMMUNEOS_ADMIN_USERNAME)}"
ADMIN_PASS="${COMMUNEOS_ADMIN_PASSWORD:-$(from_env COMMUNEOS_ADMIN_PASSWORD)}"
# Cùng quy ước với docker-compose.yml: chưa đặt biến thì là các gói mẫu; đặt rỗng thì chỉ có lõi, không gói nào.
if [ "${COMMUNEOS_MODULES+x}" = x ]; then MODULES="$COMMUNEOS_MODULES"
elif grep -q '^COMMUNEOS_MODULES=' .env 2>/dev/null; then MODULES=$(from_env COMMUNEOS_MODULES)
else MODULES=xa,doanh-nghiep; fi
MODULES=$(echo "$MODULES" | tr ', ' '\n\n' | sed '/^$/d' | sort | paste -sd, -)
FAIL=0

ok()   { echo "  ĐẠT  $1"; }
fail() { echo "  LỖI  $1"; FAIL=1; }
jget() { python3 -c "import json,sys
try:
  d=json.load(sys.stdin); print($1)
except Exception: print('')"; }
token() {
  curl -s -X POST "$KC/realms/communeos/protocol/openid-connect/token" -d grant_type=password -d client_id=commune-app \
    --data-urlencode username="$1" --data-urlencode password="$2" | jget 'd.get("access_token","")'
}
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
sql() { $COMPOSE exec -T db sh -c 'psql -At -U "$POSTGRES_USER" -d "$POSTGRES_DB"' ; }

echo "Kiểm thử lõi dùng chung ($GW), gói cần có: ${MODULES:-(không gói nào)}"

# 1. Gói đã cài: đúng danh sách COMMUNEOS_MODULES; xem được khi chưa đăng nhập (cổng dùng để kiểm tra sức khỏe).
# Không kết nối được thì dừng ngay: các mục sau sẽ không có ý nghĩa (và danh sách rỗng không được coi là khớp).
got=$(curl -fsS -X POST -H 'Content-Type: application/json' -d '{}' "$GW/public/rpc/public_platform" |
  python3 -c 'import json,sys; print(",".join(sorted(m["name"] for m in json.load(sys.stdin)["modules"])))') ||
  { echo "  LỖI  Không đọc được $GW/public/rpc/public_platform"; echo "KẾT QUẢ: CÓ LỖI"; exit 1; }
[ "$got" = "$MODULES" ] && ok "Gói đã cài khớp COMMUNEOS_MODULES ($got), xem công khai qua /public/rpc/public_platform" ||
  fail "Gói đã cài '$got', cần '$MODULES'"

# 1b. Dịch thuật, bản địa hóa (Tầng 1): mỗi gói đã cài có khai báo "i18n" thì lõi trả đủ bản dịch tiếng Anh của gói
# (đúng số khóa trong tệp), xem được khi chưa đăng nhập; ngôn ngữ chưa hỗ trợ thì về ngôn ngữ mặc định (vi).
i18n=$(curl -fsS -X POST -H 'Content-Type: application/json' -d '{"p_lang":"en"}' "$GW/public/rpc/i18n_bundle" |
  ROOT="$PWD" MODULES="$MODULES" python3 -c '
import json, os, sys
d = json.load(sys.stdin); bad = []
if d["lang"] != "en" or "en" not in [l["code"] for l in d["locales"]]: bad.append("lang")
for m in [x for x in os.environ["MODULES"].split(",") if x]:
    man = json.load(open(os.path.join(os.environ["ROOT"], "modules", m, "module.json"), encoding="utf-8"))
    f = man.get("i18n", {}).get("en")
    if not f: continue
    want = json.load(open(os.path.join(os.environ["ROOT"], "modules", m, f), encoding="utf-8"))
    if d["modules"].get(m) != want: bad.append(m)
print(",".join(bad) or "ok")') || i18n="không đọc được"
fb=$(curl -fsS -X POST -H 'Content-Type: application/json' -d '{"p_lang":"xx"}' "$GW/public/rpc/i18n_bundle" |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["lang"])') || fb="?"
[ "$i18n" = ok ] && [ "$fb" = vi ] && ok "Bản dịch của lõi và các gói đầy đủ qua /public/rpc/i18n_bundle; ngôn ngữ lạ về tiếng Việt" ||
  fail "Bản dịch: $i18n, ngôn ngữ lạ trả '$fb'"

# 2. Không có token thì không đọc được API dữ liệu; quản trị hệ thống đọc được danh sách gói, đơn vị.
QT=$(token "$ADMIN_USER" "$ADMIN_PASS")
c1=$(code "$GW/rest/tenants"); c2=$(code -H "Authorization: Bearer $QT" "$GW/rest/modules")
c3=$(code -H "Authorization: Bearer $QT" "$GW/rest/tenants")
[ "$c1" = "401" ] && [ "$c2" = "200" ] && [ "$c3" = "200" ] &&
  ok "Không token bị chặn (401); quản trị hệ thống đọc được /rest/modules, /rest/tenants" ||
  fail "Không token $c1, modules $c2, tenants $c3"

# 3. Đơn vị: quản trị tạo đơn vị kèm lãnh đạo qua dịch vụ tài khoản; token của lãnh đạo mang đúng đơn vị; đơn vị khác
#    không thấy nhau; hủy được đơn vị vừa tạo.
post() { curl -s -w '\t%{http_code}' -X POST -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -d "$3" "$GW$2" |
  python3 -c 'import sys; b,_,c=sys.stdin.read().rpartition("\t"); print(c+"\t"+b)'; }
T="dv-kt-$(date +%s)"; L="ld.$T"; M1=$(echo "$MODULES" | cut -d, -f1)
chosen="[]"; [ -z "$M1" ] || chosen="[\"$M1\"]"
r=$(post "$QT" /accounts/tenants "{\"code\":\"$T\",\"name\":\"Đơn vị kiểm thử\",\"modules\":$chosen,\"leaderUsername\":\"$L\",\"leaderFullName\":\"Kiểm Thử\"}")
tmp=$(echo "$r" | cut -f2- | jget 'd.get("leader",{}).get("temporaryPassword","")')
curl -s -o /dev/null -X POST -H 'Content-Type: application/json' \
  -d "{\"username\":\"$L\",\"currentPassword\":\"$tmp\",\"newPassword\":\"KiemThu2026x\"}" "$GW/accounts/first-password"
LT=$(token "$L" KiemThu2026x)
claim=$(echo "$LT" | cut -d. -f2 | python3 -c 'import base64,json,sys; s=sys.stdin.read().strip(); print(json.loads(base64.urlsafe_b64decode(s+"="*(-len(s)%4))).get("tenant_id",""))' 2>/dev/null)
seen=$(curl -s -H "Authorization: Bearer $LT" "$GW/rest/tenants?select=code" | jget '",".join(t["code"] for t in d)')
[ "$(echo "$r" | cut -f1)" = "201" ] && [ "$claim" = "$T" ] && [ "$seen" = "$T" ] &&
  ok "Tạo đơn vị kèm lãnh đạo qua API tài khoản; token mang đúng đơn vị; lãnh đạo chỉ thấy đơn vị mình" ||
  fail "Tạo đơn vị: $(echo "$r" | cut -f1), đơn vị trong token '$claim', thấy '$seen'"

# 3b. Gói theo đơn vị: đơn vị chỉ dùng gói được bật lúc tạo; tắt được; không bật được gói chưa cài.
mods() { curl -s -X POST -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -d '{}' "$GW/rest/rpc/my_modules" | jget '",".join(d)'; }
setm() { curl -s -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer $1" -H 'Content-Type: application/json' \
  -d "{\"tenant_code\":\"$T\",\"module\":\"$2\",\"enabled\":$3}" "$GW/rest/rpc/set_tenant_module"; }
if [ -n "$M1" ]; then
  m1=$(mods "$LT"); c1=$(setm "$QT" "$M1" false); m2=$(mods "$LT"); c2=$(setm "$QT" khong-co true); c3=$(setm "$LT" "$M1" true)
  [ "$m1" = "$M1" ] && [ "$c1" = "200" ] && [ "$m2" = "" ] && [ "$c2" = "400" ] && [ "$c3" = "403" ] &&
    ok "Gói theo đơn vị: đơn vị mới dùng đúng gói chọn khi tạo ($M1); tắt được; gói chưa cài bị từ chối (400); lãnh đạo không tự bật gói (403)" ||
    fail "Gói theo đơn vị: lúc tạo '$m1', tắt $c1 → '$m2', gói chưa cài $c2, lãnh đạo tự bật $c3"
else
  # Chỉ có lõi: đơn vị vẫn tạo được, chưa dùng gói nào; không bật được gói chưa cài.
  m1=$(mods "$LT"); c2=$(setm "$QT" khong-co true); c3=$(setm "$LT" khong-co true)
  [ "$m1" = "" ] && [ "$c2" = "400" ] && [ "$c3" = "403" ] &&
    ok "Chỉ có lõi: đơn vị mới chưa dùng gói nào; gói chưa cài bị từ chối (400); lãnh đạo không tự bật gói (403)" ||
    fail "Chỉ có lõi: gói của đơn vị '$m1', quản trị bật gói lạ $c2, lãnh đạo $c3"
fi

# 3c. Loại đơn vị: đơn vị nhận loại của gói được chọn khi tạo; gói chỉ bật được cho đúng loại gói khai báo.
kind=$(curl -s -H "Authorization: Bearer $QT" "$GW/rest/tenants?code=eq.$T&select=kind" | jget 'd[0]["kind"] if d else ""')
other=$(curl -s -H "Authorization: Bearer $QT" "$GW/rest/modules?select=name,kind_code&kind_code=neq.$kind" | jget 'd[0]["name"] if d else ""')
if [ -n "$kind" ] && [ -n "$other" ]; then
  c=$(setm "$QT" "$other" true)
  [ "$c" = "400" ] && ok "Loại đơn vị: đơn vị loại '$kind' không bật được gói '$other' của loại khác (400)" ||
    fail "Loại đơn vị: đơn vị loại '$kind' bật gói '$other' trả $c, phải 400"
else
  ok "Loại đơn vị: đơn vị mới loại '${kind:-chưa phân loại}' (chỉ một loại đơn vị được cài, không có gói loại khác để thử)"
fi

# 4. Sổ ghi nhận: chuỗi của mọi đơn vị nguyên vẹn; không sửa được qua API.
bad=$(curl -s -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/json' -d '{}' "$GW/rest/rpc/verify_ledger" |
  python3 -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: d=None
print(",".join(r["tenant_code"] for r in d if not r["ok"]) if isinstance(d,list) else "LOI")')
c=$(code -X DELETE -H "Authorization: Bearer $QT" "$GW/rest/ledger?seq=eq.1")
[ "$bad" = "" ] && [ "$c" != "000" ] && [ "$c" != "200" ] && [ "$c" != "204" ] && ok "Sổ ghi nhận của mọi đơn vị nguyên vẹn; không xóa được qua API" ||
  fail "Sổ ghi nhận hỏng ở '$bad', xóa qua API trả $c"

# 4b. Tác tử AI và thông báo của lõi chạy khi không có gói nào: tác tử "theo dõi tiến độ" có sẵn; người của đơn vị gửi,
#     đọc thông báo dùng chung (core/db/init/13-thong-bao.sql, 14-tac-tu.sql).
ag=$(curl -s -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/json' -d '{}' "$GW/rest/rpc/agent_overview" |
  jget '",".join(a["module"]+"/"+a["name"] for a in d) if isinstance(d,list) else "LOI"')
c1=$(code -X POST -H "Authorization: Bearer $LT" -H 'Content-Type: application/json' \
  -d '{"p_title":"Thông báo kiểm thử","p_role":"staff"}' "$GW/rest/rpc/notification_send")
nt=$(curl -s -H "Authorization: Bearer $LT" "$GW/rest/notifications?select=title" | jget '",".join(n["title"] for n in d) if isinstance(d,list) else "LOI"')
echo "$ag" | grep -q "core/theo-doi-tien-do" && [ "$c1" = "200" ] && [ "$nt" = "Thông báo kiểm thử" ] &&
  ok "Tác tử AI của lõi có sẵn ($ag); thông báo của lõi gửi, đọc được trong đơn vị" ||
  fail "Tác tử của lõi '$ag', gửi thông báo $c1, đọc được '$nt'"

# 5. Quy trình: loại đối tượng chưa khai báo trong gói nào → 404; dịch vụ điều phối và Flowable chạy.
c1=$(code -H "Authorization: Bearer $QT" "$GW/workflow/khong-co/1/actions"); c2=$(code -H "Authorization: Bearer $QT" "$GW/workflow/health")
[ "$c1" = "404" ] && [ "$c2" = "200" ] && ok "Quy trình: loại chưa khai báo trả 404; dịch vụ điều phối, Flowable chạy" ||
  fail "Quy trình: loại lạ $c1, health $c2"

# 5b. Tệp đính kèm: loại đối tượng chưa khai báo trong gói nào → 404; không token → 401; gọi thẳng hàm ghi tệp bị chặn.
c1=$(code -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/pdf' --data-binary '%PDF-1.4' "$GW/files/khong-co/1/attachments")
c2=$(code "$GW/files/attachments/00000000-0000-0000-0000-000000000000")
c3=$(code -X POST -H "Authorization: Bearer $LT" -H 'Content-Type: application/json' \
  -d '{"module":"x","resource":"x","ref_id":"1","original_name":"a","mime_type":"application/pdf","size_bytes":1,"sha256":"0","storage_key":"x"}' \
  "$GW/rest/rpc/attachment_register")
[ "$c1" = "404" ] && [ "$c2" = "401" ] && [ "$c3" = "403" ] &&
  ok "Tệp đính kèm: loại chưa khai báo trả 404; không token 401; gọi thẳng hàm ghi tệp bị chặn (403)" ||
  fail "Tệp đính kèm: loại lạ $c1, không token $c2, gọi thẳng $c3"

# 5c. Kho tri thức của lõi: người của đơn vị đọc được danh sách tài liệu; hàm tìm kiếm, tạo vector chỉ cho ai-gateway.
c1=$(code -H "Authorization: Bearer $QT" "$GW/rest/knowledge_documents")
c2=$(code -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/json' -d '{"p_query":"x"}' "$GW/rest/rpc/core_knowledge_search")
c3=$(code -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/json' -d '{"p_model":"x"}' "$GW/rest/rpc/core_knowledge_pending")
[ "$c1" = "200" ] && [ "$c2" = "403" ] && [ "$c3" = "403" ] &&
  ok "Kho tri thức: /rest/knowledge_documents đọc được; tìm kiếm, tạo vector chỉ dịch vụ AI gọi được (403)" ||
  fail "Kho tri thức: danh sách $c1, tìm kiếm $c2, tạo vector $c3"

# 5d. Vai trò của gói: lãnh đạo đọc được vai trò gán được (gói đơn vị đã bật); vai trò lạ, vai trò của lõi bị từ chối.
c1=$(code -H "Authorization: Bearer $LT" "$GW/rest/module_roles")
c2=$(code -X PUT -H "Authorization: Bearer $LT" -H 'Content-Type: application/json' -d '{"roles":["khong-co:vai-tro"]}' "$GW/accounts/staff/00000000-0000-0000-0000-000000000000/roles")
c3=$(code -X PUT -H "Authorization: Bearer $LT" -H 'Content-Type: application/json' -d '{"roles":["leader"]}' "$GW/accounts/staff/00000000-0000-0000-0000-000000000000/roles")
[ "$c1" = "200" ] && [ "$c2" = "400" ] && [ "$c3" = "400" ] &&
  ok "Vai trò của gói: /rest/module_roles đọc được; gán vai trò không thuộc gói đơn vị đã bật, vai trò của lõi bị từ chối (400)" ||
  fail "Vai trò của gói: danh sách $c1, vai trò lạ $c2, vai trò lõi $c3"

# 5e. Trung tâm điều hành: số liệu do lõi tính theo quyền người gọi; khách không gọi được; lãnh đạo chỉ thấy đơn vị mình;
#     quản trị hệ thống thấy so sánh các đơn vị nhưng không thấy dữ liệu nghiệp vụ; biểu đồ chỉ của gói đơn vị đang dùng.
rpcj() { curl -s -X POST -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -d "$3" "$GW/rest/rpc/$2"; }
c0=$(code -X POST -H 'Content-Type: application/json' -d '{}' "$GW/rest/rpc/ops_summary")
own=$(rpcj "$LT" ops_summary '{"p_days":30}' | jget '"%s|%s|%s|%s|%s" % (d["scope"], d["tenant_code"], d["tenants"], len(d["daily"]), d["totals"]["new"])')
sys=$(rpcj "$QT" ops_summary '{"p_days":1000}' | jget '"%s|%s|%s|%s" % (d["scope"], d["days"], "'"$T"'" in [t["tenant_code"] for t in d["tenants"]], d["resources"])')
wid=$(rpcj "$LT" ops_widgets '{}' | jget '",".join(sorted({w["module"] for w in d}))')
[ "$c0" = "401" ] && [ "$own" = "tenant|$T|None|30|0" ] && [ "$sys" = "system|366|True|[]" ] && { [ "$wid" = "$M1" ] || [ -z "$wid" ]; } &&
  ok "Trung tâm điều hành: khách bị chặn (401); lãnh đạo chỉ thấy đơn vị mình (30 ngày, đủ từng ngày); quản trị thấy so sánh các đơn vị, không thấy dữ liệu nghiệp vụ; biểu đồ chỉ của gói đơn vị dùng" ||
  fail "Trung tâm điều hành: khách $c0, lãnh đạo '$own', quản trị '$sys', biểu đồ của gói '$wid' (đơn vị dùng '$M1')"

# 5f. Quản trị dữ liệu của báo cáo: mỗi báo cáo kèm mốc căn cứ (dòng sổ ghi nhận), phả hệ (số liệu lấy từ đâu) và kiểm
#     tra chất lượng tự động; chuỗi băm của sổ và mốc ký số đạt.
gov=$(rpcj "$QT" ops_summary '{"p_days":30}' | jget '"%s|%s|%s" % ((d["governance"]["basis"]["ledger_seq"] is not None) == (d["governance"]["basis"]["entries"] > 0),
  d["governance"]["lineage"][0]["module"], "|".join(str({x["code"]: x["ok"] for x in d["governance"]["quality"]}.get(k))
  for k in ("ledger_chain", "ledger_signed", "timestamps")))')
lgov=$(rpcj "$LT" ops_summary '{"p_days":30}' | jget '"%s|%s" % (sorted(x["code"] for x in d["governance"]["quality"]) ==
  ["freshness", "ledger_chain", "ledger_signed", "timestamps", "traceable"], d["governance"]["basis"]["ledger_hash"] is None or len(d["governance"]["basis"]["ledger_hash"]) == 64)')
[ "$gov" = "True|core|True|True|True" ] && [ "$lgov" = "True|True" ] &&
  ok "Báo cáo tổng hợp kèm mốc căn cứ trên sổ ghi nhận, phả hệ số liệu và kiểm tra chất lượng (chuỗi băm, mốc ký số, thời điểm) đều đạt" ||
  fail "Quản trị dữ liệu của báo cáo: quản trị '$gov', lãnh đạo '$lgov'"

# 5g. Hồ dữ liệu (vòng đời dữ liệu): chuyển các ngày đã khép sổ sang Parquet; số dòng trong hồ khớp cơ sở dữ liệu; chạy
#     lại không chuyển trùng; người của đơn vị khác không thấy; tệp Parquet bị sửa thì phân tích từ chối (409).
$COMPOSE exec -T lake python service.py --once >/dev/null 2>&1
again=$($COMPOSE exec -T lake python service.py --once 2>/dev/null | grep -o '[0-9]\+' | head -1)
range=$(echo "SELECT (now() AT TIME ZONE public.ops_timezone())::date - 399, (now() AT TIME ZONE public.ops_timezone())::date - 1" |
  sql | tr '|' ' ')
from=${range% *}; to=${range#* }
db_rows=$(echo "SELECT count(*) FROM ledger_entries WHERE created_at >= ('$from'::date)::timestamp AT TIME ZONE public.ops_timezone()
  AND created_at < ('$to'::date + 1)::timestamp AT TIME ZONE public.ops_timezone()" | sql)
lake=$(curl -s -H "Authorization: Bearer $QT" "$GW/lake/so_ghi_nhan/daily?from=$from&to=$to" |
  jget '"%s|%s" % (d["rows"], d["verified_sha256"] == d["partitions"])')
own=$(curl -s -H "Authorization: Bearer $LT" "$GW/lake/datasets" | jget 'sum(x["tenants"] for x in d["datasets"])')
c=$(code "$GW/lake/datasets")
key=$(echo "SELECT object_key FROM core_lake_partitions WHERE dataset = 'so_ghi_nhan' ORDER BY day DESC LIMIT 1" | sql)
# Bản cài mới có thể chưa có ngày nào khép sổ (mọi dòng sổ đều của hôm nay): không có tệp để thử sửa.
tamper=409
if [ -n "$key" ]; then
  $COMPOSE exec -T lake python -c "import service as s, sys; st, b = s.s3('GET', sys.argv[1]); open('/tmp/goc', 'wb').write(b); s.s3('PUT', sys.argv[1], b + b'x')" "$key"
  tamper=$(code -H "Authorization: Bearer $QT" "$GW/lake/so_ghi_nhan/daily?from=$from&to=$to")
  $COMPOSE exec -T lake python -c "import service as s, sys; s.s3('PUT', sys.argv[1], open('/tmp/goc', 'rb').read())" "$key"
fi
[ "$lake" = "$db_rows|True" ] && [ "$again" = "0" ] && [ "$own" = "0" ] && [ "$c" = "401" ] && [ "$tamper" = "409" ] &&
  ok "Hồ dữ liệu: $db_rows dòng sổ ghi nhận đã chuyển sang Parquet khớp cơ sở dữ liệu, mọi tệp kiểm SHA-256; chạy lại không chuyển trùng; đơn vị khác không thấy; tệp bị sửa bị từ chối (409)" ||
  fail "Hồ dữ liệu: hồ '$lake', cơ sở dữ liệu $db_rows, chạy lại chuyển '$again', đơn vị mới thấy '$own' đơn vị, không token $c, tệp bị sửa $tamper"

# 6. Không cài gói xã thì lõi không có bảng, API nào của gói xã.
case ",$MODULES," in
  *,xa,*) echo "  BỎ QUA  Lõi không chứa bảng của gói xã (gói xã đang được cài)" ;;
  *)
    tables=$(echo "SELECT count(*) FROM pg_tables WHERE schemaname='public' AND tablename IN ('citizens','procedures','applications','application_events')" | sql)
    c=$(code -H "Authorization: Bearer $QT" "$GW/rest/dossiers")
    reg=$(code -X POST -H 'Content-Type: application/json' -d '{}' "$GW/public/accounts/register")
    doc=$(code -H "Authorization: Bearer $QT" "$GW/files/documents/00000000-0000-0000-0000-000000000000")
    pub=$(code -X POST -H 'Content-Type: application/json' -d '{}' "$GW/public/rpc/procedure_catalog")
    [ "$tables" = "0" ] && [ "$c" = "404" ] && [ "$reg" = "404" ] && [ "$doc" = "404" ] && [ "$pub" = "404" ] &&
      ok "Không cài gói xã: không có bảng công dân, thủ tục, hồ sơ; /rest/dossiers, đăng ký công dân, giấy tờ hồ sơ, danh mục thủ tục đều 404" ||
      fail "Không cài gói xã mà còn $tables bảng của gói xã; /rest/dossiers $c, đăng ký $reg, giấy tờ $doc, danh mục thủ tục $pub"
    ;;
esac

# Dọn: xóa tài khoản lãnh đạo (quản trị Keycloak trong .env), hủy đơn vị vừa tạo.
KA=$(curl -s -X POST "$KC/realms/master/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli \
  --data-urlencode username="${KEYCLOAK_ADMIN:-$(from_env KEYCLOAK_ADMIN)}" \
  --data-urlencode password="${KEYCLOAK_ADMIN_PASSWORD:-$(from_env KEYCLOAK_ADMIN_PASSWORD)}" | jget 'd.get("access_token","")')
uid=$(curl -s -H "Authorization: Bearer $KA" "$KC/admin/realms/communeos/users?exact=true&username=$L" | jget 'd[0]["id"] if d else ""')
[ -n "$uid" ] && curl -s -o /dev/null -X DELETE -H "Authorization: Bearer $KA" "$KC/admin/realms/communeos/users/$uid"
c=$(code -X POST -H "Authorization: Bearer $QT" -H 'Content-Type: application/json' -d "{\"p_code\":\"$T\"}" "$GW/rest/rpc/remove_new_tenant")
[ "$c" = "200" ] && ok "Hủy được đơn vị vừa tạo (chưa có dữ liệu)" || fail "Hủy đơn vị vừa tạo trả $c"

[ "$FAIL" = "0" ] && echo "KẾT QUẢ: ĐẠT" || { echo "KẾT QUẢ: CÓ LỖI"; exit 1; }
