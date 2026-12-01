-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Hồ dữ liệu (nguyên lý Phân tách theo vòng đời dữ liệu): PostgreSQL giữ dữ liệu nóng cho giao dịch tác nghiệp; dịch vụ
-- core/lake tự chuyển dữ liệu của từng ngày đã khép sổ sang tệp Parquet trong kho S3 của lõi (bucket communeos-lake),
-- phân vùng theo đơn vị / tập dữ liệu / ngày, có SHA-256 và số dòng đối chiếu với cơ sở dữ liệu. Phân tích lịch sử đọc
-- Parquet bằng DuckDB trong dịch vụ đó, không chạy truy vấn nặng trên cơ sở dữ liệu nghiệp vụ.
--
-- Tập dữ liệu là một bảng ảo trong schema "lake" có cột tenant_id uuid và ts timestamptz (thời điểm phát sinh), cùng các
-- cột muốn phân tích (không đưa dữ liệu cá nhân). Lõi có sẵn tập "so_ghi_nhan" (sổ ghi nhận của mọi gói); gói thêm tập
-- riêng ở mục "lake" của module.json: [{ "name", "title", "view", "dimension" }] (migrate.sh gọi lake_registry_sync).
-- Bản ghi phân vùng không bị xóa khi gỡ gói (tập dữ liệu chỉ chuyển sang ngừng chuyển mới): lịch sử vẫn tra được.
-- Chạy lại nhiều lần không lỗi.

CREATE SCHEMA IF NOT EXISTS lake;
REVOKE ALL ON SCHEMA lake FROM PUBLIC;

CREATE TABLE IF NOT EXISTS core_lake_datasets (
  name      text PRIMARY KEY CHECK (name ~ '^[a-z][a-z0-9_]{0,40}$'),
  module    text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  title     text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 120),
  view_name text NOT NULL CHECK (view_name ~ '^[a-z][a-z0-9_]{0,62}$'),
  dimension text CHECK (dimension ~ '^[a-z][a-z0-9_]{0,62}$'),
  active    boolean NOT NULL DEFAULT true
);
REVOKE ALL ON core_lake_datasets FROM PUBLIC;

CREATE TABLE IF NOT EXISTS core_lake_partitions (
  dataset     text NOT NULL REFERENCES core_lake_datasets(name),
  tenant_id   uuid NOT NULL REFERENCES tenants(id),
  day         date NOT NULL,
  object_key  text NOT NULL CHECK (object_key ~ '^tenant=[a-z0-9-]+/dataset=[a-z0-9_]+/day=\d{4}-\d{2}-\d{2}/[0-9a-f]{16}\.parquet$'),
  sha256      text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  row_count   int  NOT NULL CHECK (row_count > 0),
  exported_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (dataset, tenant_id, day)
);
REVOKE ALL ON core_lake_partitions FROM PUBLIC;

-- ===== Tập dữ liệu có sẵn của lõi: sổ ghi nhận (mọi bước của mọi gói, đã có mã băm) =====
-- Không đưa người thực hiện (actor) vào hồ dữ liệu: phân tích không cần dữ liệu cá nhân.
CREATE OR REPLACE VIEW lake.so_ghi_nhan AS
SELECT l.tenant_id, l.created_at AS ts, l.seq, l.ref_id, l.action, l.hash
FROM ledger_entries l;
INSERT INTO core_lake_datasets (name, module, title, view_name, dimension)
VALUES ('so_ghi_nhan', 'core', 'Sổ ghi nhận: các bước xử lý của mọi gói', 'so_ghi_nhan', 'action')
ON CONFLICT (name) DO UPDATE SET module = 'core', title = EXCLUDED.title, view_name = EXCLUDED.view_name,
  dimension = EXCLUDED.dimension, active = true;

-- Đồng bộ tập dữ liệu của gói từ module.json (mục "lake"); tập bỏ khỏi module.json chuyển sang ngừng chuyển mới.
CREATE OR REPLACE FUNCTION public.lake_registry_sync(p_module text, p_items json) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE i json;
BEGIN
  FOR i IN SELECT * FROM json_array_elements(coalesce(p_items, '[]'::json)) LOOP
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'lake' AND table_name = i ->> 'view'
                     AND column_name = 'tenant_id')
       OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'lake' AND table_name = i ->> 'view'
                        AND column_name = 'ts') THEN
      RAISE EXCEPTION 'Gói %: tập dữ liệu % cần bảng ảo lake.% có cột tenant_id và ts', p_module, i ->> 'name', i ->> 'view';
    END IF;
    IF EXISTS (SELECT 1 FROM core_lake_datasets WHERE name = i ->> 'name' AND module <> p_module) THEN
      RAISE EXCEPTION 'Gói % khai báo tập dữ liệu % trùng tên với gói khác', p_module, i ->> 'name';
    END IF;
    INSERT INTO core_lake_datasets (name, module, title, view_name, dimension, active)
    VALUES (i ->> 'name', p_module, coalesce(nullif(btrim(i ->> 'title'), ''), i ->> 'name'), i ->> 'view',
            nullif(i ->> 'dimension', ''), true)
    ON CONFLICT (name) DO UPDATE SET title = EXCLUDED.title, view_name = EXCLUDED.view_name,
      dimension = EXCLUDED.dimension, active = true;
  END LOOP;
  UPDATE core_lake_datasets SET active = false
  WHERE module = p_module
    AND name NOT IN (SELECT x ->> 'name' FROM json_array_elements(coalesce(p_items, '[]'::json)) x);
END $$;
REVOKE ALL ON FUNCTION public.lake_registry_sync(text, json) FROM PUBLIC;

-- Múi giờ chia ngày là của lõi (public.ops_timezone, 12-dieu-hanh.sql); mỗi hàm đọc một lần vào biến rồi truyền vào
-- truy vấn (đọc lại cho từng dòng rất chậm vì phải tra danh mục múi giờ).
DROP FUNCTION IF EXISTS public.lake_day_start(date);

-- ===== Hàm cho dịch vụ core/lake (X-Workflow-Token) =====
-- Phân vùng (tập, đơn vị, ngày đã khép sổ) cần chuyển: chưa chuyển, hoặc cơ sở dữ liệu nay có nhiều dòng hơn bản đã
-- chuyển (dữ liệu nạp lùi). Mỗi đơn vị chỉ quét từ 3 ngày trước ngày mới nhất đã chuyển, nên mỗi lần chạy chỉ đọc
-- phần dữ liệu mới, không quét lại cả bảng.
CREATE OR REPLACE FUNCTION api.system_lake_pending(p_limit int DEFAULT 50) RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  d record;
  v_tz text := public.ops_timezone();
  v_today timestamptz;
  v_out json[] := '{}';
  r json;
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  v_today := (now() AT TIME ZONE v_tz)::date::timestamp AT TIME ZONE v_tz;
  FOR d IN SELECT * FROM core_lake_datasets WHERE active ORDER BY module = 'core' DESC, name LOOP
    FOR r IN EXECUTE format($q$
      WITH w AS (SELECT tenant_id, max(day) AS last_day FROM core_lake_partitions WHERE dataset = $1 GROUP BY tenant_id),
      c AS (
        SELECT v.tenant_id, (v.ts AT TIME ZONE $4)::date AS day, count(*)::int AS n
        FROM lake.%I v LEFT JOIN w ON w.tenant_id = v.tenant_id
        WHERE v.ts < $2 AND (w.last_day IS NULL OR v.ts >= (w.last_day - 3)::timestamp AT TIME ZONE $4)
        GROUP BY 1, 2)
      SELECT json_build_object('dataset', $1, 'tenant_id', c.tenant_id, 'tenant_code', t.code, 'day', c.day, 'rows', c.n)
      FROM c JOIN tenants t ON t.id = c.tenant_id
      LEFT JOIN core_lake_partitions p ON p.dataset = $1 AND p.tenant_id = c.tenant_id AND p.day = c.day
      WHERE p.day IS NULL OR p.row_count < c.n
      ORDER BY c.day, t.code LIMIT $3$q$, d.view_name)
    USING d.name, v_today, p_limit, v_tz LOOP
      v_out := v_out || r;
      IF cardinality(v_out) >= p_limit THEN RETURN array_to_json(v_out); END IF;
    END LOOP;
  END LOOP;
  RETURN array_to_json(v_out);
END $$;

-- Các dòng của một phân vùng (không có cột tenant_id), sắp theo thời điểm.
CREATE OR REPLACE FUNCTION api.system_lake_rows(p_dataset text, p_tenant uuid, p_day date) RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_view text; r json; v_tz text := public.ops_timezone();
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  SELECT view_name INTO v_view FROM core_lake_datasets WHERE name = p_dataset;
  IF v_view IS NULL THEN RAISE EXCEPTION 'Không có tập dữ liệu %', p_dataset USING ERRCODE = '22023'; END IF;
  EXECUTE format('SELECT coalesce(json_agg(to_jsonb(v) - ''tenant_id'' ORDER BY v.ts), ''[]''::json) FROM lake.%I v
                   WHERE v.tenant_id = $1 AND v.ts >= $2::timestamp AT TIME ZONE $3
                     AND v.ts < ($2 + 1)::timestamp AT TIME ZONE $3', v_view)
  INTO r USING p_tenant, p_day, v_tz;
  RETURN r;
END $$;

-- Ghi nhận phân vùng đã lưu xong. Số dòng phải bằng số dòng hiện có của ngày đó (không ghi nhận tệp thiếu dòng).
CREATE OR REPLACE FUNCTION api.system_lake_commit(
  p_dataset text, p_tenant uuid, p_day date, p_key text, p_sha256 text, p_rows int
) RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_view text; v_n int; v_tz text := public.ops_timezone();
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  SELECT view_name INTO v_view FROM core_lake_datasets WHERE name = p_dataset;
  IF v_view IS NULL THEN RAISE EXCEPTION 'Không có tập dữ liệu %', p_dataset USING ERRCODE = '22023'; END IF;
  IF p_day >= (now() AT TIME ZONE v_tz)::date THEN
    RAISE EXCEPTION 'Ngày % chưa khép sổ', p_day USING ERRCODE = '22023';
  END IF;
  EXECUTE format('SELECT count(*) FROM lake.%I v WHERE v.tenant_id = $1 AND v.ts >= $2::timestamp AT TIME ZONE $3
                   AND v.ts < ($2 + 1)::timestamp AT TIME ZONE $3', v_view)
  INTO v_n USING p_tenant, p_day, v_tz;
  IF v_n <> p_rows THEN
    RAISE EXCEPTION 'Số dòng không khớp: tệp % dòng, cơ sở dữ liệu % dòng', p_rows, v_n USING ERRCODE = '22023';
  END IF;
  INSERT INTO core_lake_partitions (dataset, tenant_id, day, object_key, sha256, row_count)
  VALUES (p_dataset, p_tenant, p_day, p_key, p_sha256, p_rows)
  ON CONFLICT (dataset, tenant_id, day) DO UPDATE SET object_key = EXCLUDED.object_key, sha256 = EXCLUDED.sha256,
    row_count = EXCLUDED.row_count, exported_at = now();
  RETURN json_build_object('dataset', p_dataset, 'day', p_day, 'rows', p_rows);
END $$;

REVOKE ALL ON FUNCTION api.system_lake_pending(int), api.system_lake_rows(text, uuid, date),
  api.system_lake_commit(text, uuid, date, text, text, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.system_lake_pending(int), api.system_lake_rows(text, uuid, date),
  api.system_lake_commit(text, uuid, date, text, text, int) TO web_anon;

-- ===== Cho người dùng (qua /rest và dịch vụ /lake) =====
-- Danh mục phân vùng theo quyền người gọi (như api.ledger): người của đơn vị thấy đơn vị mình, quản trị thấy mọi đơn vị.
-- Dịch vụ /lake đọc bảng ảo này bằng chính token của người gọi rồi chỉ đọc đúng các tệp đó: phân quyền theo lõi.
CREATE OR REPLACE VIEW api.lake_partitions AS
SELECT p.dataset, d.title AS dataset_title, d.module, d.dimension, t.code AS tenant_code, p.day, p.row_count,
       p.sha256, p.object_key, p.exported_at
FROM core_lake_partitions p
JOIN core_lake_datasets d ON d.name = p.dataset
JOIN tenants t ON t.id = p.tenant_id
WHERE public.is_sys_admin() OR t.code = public.current_tenant_code();

DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT SELECT ON api.lake_partitions TO "commune-app";
  END IF;
END $$;

COMMENT ON VIEW api.lake_partitions IS
  'Hồ dữ liệu: các phân vùng Parquet đã chuyển (tập dữ liệu, đơn vị, ngày, số dòng, SHA-256), theo quyền người gọi.';
COMMENT ON FUNCTION api.system_lake_pending(int) IS 'Hồ dữ liệu: phân vùng cần chuyển (dịch vụ core/lake, cần X-Workflow-Token).';
COMMENT ON FUNCTION api.system_lake_rows(text, uuid, date) IS 'Hồ dữ liệu: dòng của một phân vùng (dịch vụ core/lake).';
COMMENT ON FUNCTION api.system_lake_commit(text, uuid, date, text, text, int) IS
  'Hồ dữ liệu: ghi nhận phân vùng đã lưu, đối chiếu số dòng (dịch vụ core/lake).';

NOTIFY pgrst, 'reload schema';
