#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Dựng cấu trúc cơ sở dữ liệu: lõi trước, rồi từng gói nghiệp vụ, cuối cùng các tệp 9x của lõi.
#   1. core/db/init/0*-* đến 8*-* (.sql chạy bằng psql, .sh chạy bằng sh) theo thứ tự tên tệp.
#   2. Mỗi gói trong COMMUNEOS_MODULES (cách nhau bằng dấu phẩy hoặc khoảng trắng, theo thứ tự ghi):
#      các tệp trong mục "db" của modules/<gói>/module.json, đúng thứ tự khai báo; nạp tài liệu tri thức (mục
#      "knowledge") vào kho tri thức của lõi; bản dịch (mục "i18n") vào core_messages; xong thì ghi vào core_modules.
#   3. core/db/init/9*-* (mô tả API của lõi; gói có thể đã tạo lại bảng ảo của lõi).
# Mọi tệp đều chạy lại được (idempotent); db-setup chạy script này mỗi lần make up.
# Bản dịch của lõi: <CORE_DIR>/../i18n/<ngôn ngữ>.json (core/db/i18n), nạp với tên gói "core" sau bước 1.
# Biến: PG* (kết nối), POSTGRES_USER, POSTGRES_DB, COMMUNEOS_MODULES, CORE_DIR, MODULES_DIR.
set -eu

CORE_DIR="${CORE_DIR:-/setup/core/init}"
MODULES_DIR="${MODULES_DIR:-/setup/modules}"
MODULES=$(echo "${COMMUNEOS_MODULES:-}" | tr ',' ' ')
# Bỏ các NOTICE "đã có, bỏ qua" khi chạy lại; cảnh báo và lỗi vẫn hiện.
export PGOPTIONS="${PGOPTIONS:--c client_min_messages=warning}"

run() {
  case "$1" in
    *.sql) psql -q -v ON_ERROR_STOP=1 -f "$1" ;;
    *.sh) sh "$1" ;;
    *) echo "Bỏ qua $1 (chỉ chạy .sql, .sh)" ;;
  esac
}

# Nạp một tệp bản dịch JSON (core/db/init/18-ban-dia-hoa.sql, i18n_sync): i18n_load <gói> <ngôn ngữ> <tệp>.
i18n_load() {
  psql -q -v ON_ERROR_STOP=1 -v m="$1" -v l="$2" -v doc="$(cat "$3")" >/dev/null <<'SQL'
SELECT public.i18n_sync(:'m', :'l', :'doc'::json);
SQL
}

echo "Lõi: $CORE_DIR"
for f in "$CORE_DIR"/[0-8]*; do run "$f"; done
core_langs=""
for f in "$CORE_DIR"/../i18n/*.json; do
  [ -e "$f" ] || continue
  l=$(basename "$f" .json)
  i18n_load core "$l" "$f"
  core_langs="${core_langs:+$core_langs,}$l"
done
psql -q -v ON_ERROR_STOP=1 -v l="$core_langs" >/dev/null <<'SQL'
SELECT public.i18n_prune('core', string_to_array(nullif(:'l', ''), ','));
SQL

for m in $MODULES; do
  case "$m" in *[!a-z0-9-]*|'') echo "Tên gói không hợp lệ: '$m'" >&2; exit 1 ;; esac
  manifest="$MODULES_DIR/$m/module.json"
  [ -f "$manifest" ] || { echo "Không có gói '$m' ($manifest)" >&2; exit 1; }
  # Đọc module.json bằng PostgreSQL (ảnh postgres không có jq): tên, phiên bản, danh sách tệp db.
  info=$(psql -At -v ON_ERROR_STOP=1 -v manifest="$(cat "$manifest")" <<'SQL'
SELECT (:'manifest'::json ->> 'name') || '|' || (:'manifest'::json ->> 'version') || '|' || (:'manifest'::json ->> 'title');
SQL
)
  name=$(echo "$info" | cut -d'|' -f1)
  [ "$name" = "$m" ] || { echo "module.json của '$m' khai báo tên '$name'" >&2; exit 1; }
  echo "Gói $m ($(echo "$info" | cut -d'|' -f2))"
  files=$(psql -At -v ON_ERROR_STOP=1 -v manifest="$(cat "$manifest")" <<'SQL'
SELECT f FROM json_array_elements_text(coalesce(:'manifest'::json -> 'db', '[]'::json)) AS f;
SQL
)
  for f in $files; do
    case "$f" in /*|*..*) echo "Đường dẫn không hợp lệ trong $manifest: $f" >&2; exit 1 ;; esac
    run "$MODULES_DIR/$m/$f"
  done
  # Tài liệu tri thức của gói (mục "knowledge": [{ "file": "kb/...md", "audience": "staff" | "public" }]) cho trợ lý AI.
  docs=$(psql -At -v ON_ERROR_STOP=1 -v manifest="$(cat "$manifest")" <<'SQL'
SELECT (k ->> 'file') || '|' || coalesce(k ->> 'audience', 'staff')
FROM json_array_elements(coalesce(:'manifest'::json -> 'knowledge', '[]'::json)) AS k;
SQL
)
  sources=""
  for d in $docs; do
    f=${d%%|*}; aud=${d#*|}
    case "$f" in /*|*..*|*,*|'') echo "Tệp tri thức không hợp lệ trong $manifest: $f" >&2; exit 1 ;; esac
    psql -q -v ON_ERROR_STOP=1 -v m="$m" -v f="$f" -v a="$aud" -v doc="$(cat "$MODULES_DIR/$m/$f")" >/dev/null <<'SQL'
SELECT public.knowledge_load_module_doc(:'m', :'f', :'a', :'doc');
SQL
    sources="${sources:+$sources,}$f"
  done
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v s="$sources" >/dev/null <<'SQL'
SELECT public.knowledge_prune_module(:'m', string_to_array(nullif(:'s', ''), ','));
SQL
  # Bản dịch của gói (mục "i18n": { "<ngôn ngữ>": "i18n/<ngôn ngữ>.json" }); ngôn ngữ bỏ khai báo thì xóa bản dịch.
  langs=$(psql -At -v ON_ERROR_STOP=1 -v manifest="$(cat "$manifest")" <<'SQL'
SELECT key || '|' || value FROM json_each_text(coalesce(:'manifest'::json -> 'i18n', '{}'::json));
SQL
)
  declared=""
  for d in $langs; do
    l=${d%%|*}; f=${d#*|}
    case "$l" in *[!a-zA-Z-]*|'') echo "Ngôn ngữ không hợp lệ trong $manifest: $l" >&2; exit 1 ;; esac
    case "$f" in /*|*..*|'') echo "Tệp bản dịch không hợp lệ trong $manifest: $f" >&2; exit 1 ;; esac
    i18n_load "$m" "$l" "$MODULES_DIR/$m/$f"
    declared="${declared:+$declared,}$l"
  done
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v l="$declared" >/dev/null <<'SQL'
SELECT public.i18n_prune(:'m', string_to_array(nullif(:'l', ''), ','));
SQL
  # Hàm khách chưa đăng nhập được gọi qua /public/rpc (mục "publicRpc"); rest_pre_request() chặn mọi hàm khác.
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v manifest="$(cat "$manifest")" >/dev/null <<'SQL'
SELECT public.public_rpc_sync(:'m', :'manifest'::json -> 'publicRpc');
SQL
  # Vai trò của gói (mục "roles"); identity-setup tạo vai trò "<gói>:<vai trò>" trong Keycloak.
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v manifest="$(cat "$manifest")" >/dev/null <<'SQL'
SELECT public.module_roles_sync(:'m', :'manifest'::json -> 'roles');
SQL
  # Loại đối tượng có quy trình (mục "workflows"), biểu đồ riêng (mục "stats") cho số liệu điều hành của lõi,
  # tác tử AI có người duyệt (mục "agents", core/db/init/14-tac-tu.sql), danh mục cấu hình (mục "catalogs", 16-danh-muc.sql).
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v manifest="$(cat "$manifest")" >/dev/null <<'SQL'
SELECT public.workflow_registry_sync(:'m', :'manifest'::json -> 'workflows');
SELECT public.stats_widgets_sync(:'m', :'manifest'::json -> 'stats');
SELECT public.agents_sync(:'m', :'manifest'::json -> 'agents');
SELECT public.catalogs_sync(:'m', :'manifest'::json -> 'catalogs');
SELECT public.event_subscriptions_sync(:'m', :'manifest'::json -> 'eventSubscriptions');
SQL
  # Tập dữ liệu chuyển xuống hồ dữ liệu (mục "lake", core/db/init/17-ho-du-lieu.sql).
  psql -q -v ON_ERROR_STOP=1 -v m="$m" -v manifest="$(cat "$manifest")" >/dev/null <<'SQL'
SELECT public.lake_registry_sync(:'m', :'manifest'::json -> 'lake');
SQL
  psql -q -v ON_ERROR_STOP=1 -v manifest="$(cat "$manifest")" <<'SQL'
INSERT INTO core_modules (name, title, version, kind_code, kind_title, tenant_kinds)
VALUES (:'manifest'::json ->> 'name', :'manifest'::json ->> 'title', :'manifest'::json ->> 'version',
        :'manifest'::json -> 'tenantKind' ->> 'code', :'manifest'::json -> 'tenantKind' ->> 'title',
        CASE WHEN :'manifest'::json -> 'tenantKinds' IS NOT NULL
             THEN ARRAY(SELECT json_array_elements_text(:'manifest'::json -> 'tenantKinds'))
             ELSE ARRAY(SELECT x FROM (VALUES (:'manifest'::json -> 'tenantKind' ->> 'code')) v(x) WHERE x IS NOT NULL) END)
ON CONFLICT (name) DO UPDATE SET title = EXCLUDED.title, version = EXCLUDED.version, kind_code = EXCLUDED.kind_code,
  kind_title = EXCLUDED.kind_title, tenant_kinds = EXCLUDED.tenant_kinds, updated_at = now();
SQL
done

# Gói không còn trong COMMUNEOS_MODULES: chỉ xóa khỏi danh sách đã cài (và đóng hàm công khai của gói), KHÔNG xóa dữ liệu.
list=$(echo "$MODULES" | tr ' ' '\n' | sed '/^$/d' | sed "s/.*/'&'/" | paste -sd, -)
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_modules WHERE name NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_public_rpc WHERE module <> 'core' AND module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_workflows WHERE module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_stats_widgets WHERE module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_agents WHERE module <> 'core' AND module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_catalogs WHERE module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_messages WHERE module <> 'core' AND module NOT IN (${list:-''})"
psql -q -v ON_ERROR_STOP=1 -c "DELETE FROM core_event_subscriptions WHERE module NOT IN (${list:-''})"
# Tập dữ liệu của gói đã gỡ: ngừng chuyển mới, giữ danh mục phân vùng đã chuyển để lịch sử vẫn tra được.
psql -q -v ON_ERROR_STOP=1 -c "UPDATE core_lake_datasets SET active = false WHERE module <> 'core' AND module NOT IN (${list:-''})"
# Đơn vị cài trước khi có loại đơn vị: lấy loại từ gói đang bật có định nghĩa loại (xã bật gói xa → loại xa).
psql -q -v ON_ERROR_STOP=1 -c "UPDATE tenants t SET kind = (SELECT m.kind_code FROM tenant_modules tm JOIN core_modules m ON m.name = tm.module WHERE tm.tenant_id = t.id AND m.kind_code IS NOT NULL ORDER BY tm.enabled_at LIMIT 1) WHERE t.kind IS NULL"

for f in "$CORE_DIR"/9*; do [ -e "$f" ] && run "$f"; done
psql -q -v ON_ERROR_STOP=1 -c "NOTIFY pgrst, 'reload schema'"
echo "Gói đã cài: $(psql -At -c "SELECT string_agg(name || ' ' || version, ', ' ORDER BY name) FROM core_modules")"
