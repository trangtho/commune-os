-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Danh mục cấu hình của từng gói (thủ tục hành chính của gói xã, loại đơn của gói doanh nghiệp, quy trình sản xuất của
-- một gói xưởng...). Bảng quản trị là khung chung: đọc sổ đăng ký này để dựng trang "Gói nghiệp vụ", trang danh
-- mục (bảng, form thêm/sửa) và tab danh mục trong trang chi tiết đơn vị; lõi không biết danh mục nào cụ thể.
-- Gói khai báo ở mục "catalogs" của module.json (migrate.sh ghi vào core_catalogs):
--   { "name": "loai-don", "title": "Loại đơn nghỉ phép", "description": "...",
--     "view": "leave_types", "key": "code",
--     "fields": [{ "name": "title", "label": "Tên", "type": "text" | "textarea" | "number" | "boolean", "required": true }],
--     "save": "leave_type_save",                 api.<save>(p_data jsonb): thêm hoặc sửa một mục (quản trị hệ thống)
--     "tenantToggle": "leave_type_set_tenant",   api.<tenantToggle>(p_tenant text, p_key text, p_enabled boolean)
--     "page": "/thu-tuc" }                        trang riêng của gói trong bảng quản trị (thay cho trang dựng sẵn)
-- Bảng ảo api.<view> có cột khóa, các cột trong "fields" và, nếu có tenantToggle, cột enabled_tenants text[].
-- Chạy lại nhiều lần không lỗi.

CREATE TABLE IF NOT EXISTS core_catalogs (
  module        text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  name          text NOT NULL CHECK (name ~ '^[a-z][a-z0-9-]{0,62}$'),
  title         text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 120),
  description   text NOT NULL DEFAULT '' CHECK (length(description) <= 500),
  view_name     text CHECK (view_name ~ '^[a-z_][a-z0-9_]{0,62}$'),
  key_field     text NOT NULL DEFAULT 'id' CHECK (key_field ~ '^[a-z_][a-z0-9_]{0,62}$'),
  fields        jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(fields) = 'array'),
  save_rpc      text CHECK (save_rpc ~ '^[a-z_][a-z0-9_]{0,62}$'),
  tenant_rpc    text CHECK (tenant_rpc ~ '^[a-z_][a-z0-9_]{0,62}$'),
  page          text CHECK (page ~ '^/[a-z0-9/-]{1,100}$'),
  position      int  NOT NULL DEFAULT 0,
  PRIMARY KEY (module, name)
);
REVOKE ALL ON core_catalogs FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.catalogs_sync(p_module text, p_items json) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  DELETE FROM core_catalogs WHERE module = p_module;
  INSERT INTO core_catalogs (module, name, title, description, view_name, key_field, fields, save_rpc, tenant_rpc, page, position)
  SELECT p_module, c.value ->> 'name', c.value ->> 'title', coalesce(c.value ->> 'description', ''), c.value ->> 'view',
         coalesce(c.value ->> 'key', 'id'), coalesce((c.value -> 'fields')::jsonb, '[]'::jsonb), c.value ->> 'save',
         c.value ->> 'tenantToggle', c.value ->> 'page', c.ordinality::int
  FROM json_array_elements(coalesce(p_items, '[]'::json)) WITH ORDINALITY AS c;
END $$;
REVOKE ALL ON FUNCTION public.catalogs_sync(text, json) FROM PUBLIC;

-- Danh mục của các gói đang cài, kèm tên gói và các loại đơn vị dùng được gói (để trang chi tiết đơn vị chỉ hiện danh
-- mục của gói đơn vị đang bật). Chỉ quản trị hệ thống thấy.
DROP VIEW IF EXISTS api.catalogs;
CREATE VIEW api.catalogs AS
SELECT c.module, m.title AS module_title, m.kind_title, m.tenant_kinds, c.name, c.title, c.description, c.view_name AS view,
       c.key_field AS key, c.fields, c.save_rpc AS save, c.tenant_rpc AS tenant_toggle, c.page
FROM core_catalogs c JOIN core_modules m ON m.name = c.module
WHERE public.is_sys_admin()
ORDER BY c.module, c.position;

COMMENT ON VIEW api.catalogs IS
  'Danh mục cấu hình do các gói khai báo (mục "catalogs" của module.json); bảng quản trị dựng trang từ đây.';

DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT SELECT ON api.catalogs TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
