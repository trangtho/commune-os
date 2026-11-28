-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Số liệu điều hành dùng chung cho mọi gói nghiệp vụ (không gian Dữ liệu số [D]).
-- Lõi tính từ những gì mọi gói đều có, không cần gói viết thêm gì:
--   * sổ ghi nhận (05-so-ghi-nhan.sql): mỗi bước của mọi đối tượng (gửi, duyệt, từ chối, đính kèm...) kèm thời điểm;
--     quy ước: hành động "submitted" là đối tượng mới, hành động trùng một trạng thái kết thúc là đã xong;
--   * loại đối tượng có quy trình do gói khai báo (mục "workflows" trong module.json, migrate.sh ghi vào core_workflows):
--     bảng ảo của gói cho biết trạng thái hiện tại, cột "overdue" (nếu có) cho biết quá hạn.
-- Gói thêm biểu đồ riêng ở mục "stats" (migrate.sh ghi vào core_stats_widgets): hàm api.<rpc>(p_days int) trả
-- [{ "label": "...", "value": số }]. Ứng dụng gọi api.ops_summary rồi gọi từng hàm trong api.ops_widgets.
-- Mọi số liệu tính bằng quyền của người gọi: sổ ghi nhận và bảng ảo của gói đều đã lọc theo đơn vị (RLS), nên lãnh
-- đạo đơn vị chỉ thấy số của đơn vị mình; quản trị hệ thống thấy toàn hệ thống và so sánh các đơn vị.
-- Chạy lại nhiều lần không lỗi.

-- ===== Loại đối tượng có quy trình (đồng bộ từ module.json mỗi lần db-setup) =====
CREATE TABLE IF NOT EXISTS core_workflows (
  name      text PRIMARY KEY CHECK (name ~ '^[a-z][a-z0-9_-]{0,62}$'),
  module    text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  label     text NOT NULL,
  view_name text NOT NULL CHECK (view_name ~ '^[a-z][a-z0-9_-]{0,62}$'),
  final     text[] NOT NULL DEFAULT '{}'
);
REVOKE ALL ON core_workflows FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.workflow_registry_sync(p_module text, p_items json) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  DELETE FROM core_workflows WHERE module = p_module;
  INSERT INTO core_workflows (name, module, label, view_name, final)
  SELECT w ->> 'name', p_module, coalesce(nullif(btrim(w ->> 'label'), ''), w ->> 'name'), w ->> 'view',
         coalesce(ARRAY(SELECT json_array_elements_text(coalesce(w -> 'final', '[]'::json))), '{}')
  FROM json_array_elements(coalesce(p_items, '[]'::json)) AS w;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'Gói % khai báo loại đối tượng trùng tên với gói khác', p_module;
END $$;
REVOKE ALL ON FUNCTION public.workflow_registry_sync(text, json) FROM PUBLIC;

-- ===== Biểu đồ riêng của gói (mục "stats" trong module.json) =====
-- { "rpc": "ten_ham", "title": "Tiêu đề", "unit": "%" } → api.ten_ham(p_days int) trả [{ label, value }].
CREATE TABLE IF NOT EXISTS core_stats_widgets (
  module   text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  rpc      text NOT NULL CHECK (rpc ~ '^[a-z_][a-z0-9_]{0,62}$'),
  title    text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 120),
  chart    text NOT NULL DEFAULT 'bar' CHECK (chart IN ('bar')),
  unit     text NOT NULL DEFAULT '' CHECK (length(unit) <= 20),
  position int  NOT NULL DEFAULT 0,
  PRIMARY KEY (module, rpc)
);
REVOKE ALL ON core_stats_widgets FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.stats_widgets_sync(p_module text, p_items json) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  DELETE FROM core_stats_widgets WHERE module = p_module;
  INSERT INTO core_stats_widgets (module, rpc, title, chart, unit, position)
  SELECT p_module, s.value ->> 'rpc', s.value ->> 'title', coalesce(s.value ->> 'chart', 'bar'),
         coalesce(s.value ->> 'unit', ''), s.ordinality::int
  FROM json_array_elements(coalesce(p_items, '[]'::json)) WITH ORDINALITY AS s;
END $$;
REVOKE ALL ON FUNCTION public.stats_widgets_sync(text, json) FROM PUBLIC;

-- Múi giờ chia số liệu theo ngày. Đổi: UPDATE core_settings SET value = 'Asia/Bangkok' WHERE key = 'timezone';
INSERT INTO core_settings (key, value) VALUES ('timezone', 'Asia/Ho_Chi_Minh') ON CONFLICT (key) DO NOTHING;
CREATE OR REPLACE FUNCTION public.ops_timezone() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce((SELECT s.value FROM core_settings s WHERE s.key = 'timezone'
                    AND EXISTS (SELECT 1 FROM pg_timezone_names z WHERE z.name = s.value)), 'Asia/Ho_Chi_Minh')
$$;

-- Loại đối tượng có quy trình của các gói mà người gọi được xem: quản trị hệ thống thấy mọi gói đã cài, người của đơn
-- vị thấy gói đơn vị mình đang dùng. Hàm nội bộ cho api.ops_summary (đọc bảng của lõi thay người gọi).
CREATE OR REPLACE FUNCTION public.ops_workflows()
RETURNS TABLE (name text, module text, label text, view_name text, final text[])
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.name, c.module, c.label, c.view_name, c.final
  FROM core_workflows c JOIN core_modules m ON m.name = c.module
  WHERE public.is_sys_admin()
     OR EXISTS (SELECT 1 FROM tenants t WHERE t.code = public.current_tenant_code() AND t.status = 'active'
                  AND public.tenant_has_module(t.id, c.module))
  ORDER BY c.module, c.name
$$;
REVOKE ALL ON FUNCTION public.ops_workflows() FROM PUBLIC;

-- ===== API =====
-- Biểu đồ của các gói mà đơn vị người gọi đang dùng (quản trị hệ thống: mọi gói đã cài).
CREATE OR REPLACE FUNCTION api.ops_widgets()
RETURNS TABLE (module text, rpc text, title text, chart text, unit text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT w.module, w.rpc, w.title, w.chart, w.unit
  FROM core_stats_widgets w JOIN core_modules m ON m.name = w.module
  WHERE public.is_sys_admin()
     OR EXISTS (SELECT 1 FROM tenants t WHERE t.code = public.current_tenant_code() AND t.status = 'active'
                  AND public.tenant_has_module(t.id, w.module))
  ORDER BY w.module, w.position
$$;

-- Số liệu điều hành trong p_days ngày gần nhất (1–366, mặc định 30), tính bằng quyền của người gọi.
-- Trả: { generated_at, days, from, to, timezone, scope ("system" | "tenant"), tenant_code,
--        totals { new, finished, events, open, overdue },
--        daily [{ day, new, finished, events }] (đủ mọi ngày, ngày không có gì là 0),
--        resources [{ module, name, label, total, open, overdue, avg_hours, finished_in_period,
--                     by_status [{ status, count, final }] }] (người của đơn vị; quản trị hệ thống: rỗng),
--        tenants [{ tenant_code, name, status, new, finished, events, last_at }] (chỉ quản trị hệ thống) }
CREATE OR REPLACE FUNCTION api.ops_summary(p_days int DEFAULT 30) RETURNS json
LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE
  v_days      int := least(greatest(coalesce(p_days, 30), 1), 366);
  v_tz        text := public.ops_timezone();
  v_today     date := (now() AT TIME ZONE public.ops_timezone())::date;
  v_from      date := v_today - (v_days - 1);
  v_start     timestamptz;
  v_admin     boolean := public.is_sys_admin();
  v_tenant    text;
  v_final     text[];
  v_daily     json;
  v_tenants   json;
  v_resources json[] := '{}';
  v_overdue_col boolean;
  w record;
  r json;
BEGIN
  IF NOT v_admin THEN
    v_tenant := public.require_staff();
  END IF;
  v_start := v_from::timestamp AT TIME ZONE v_tz;
  SELECT coalesce(array_agg(DISTINCT f), '{}') INTO v_final FROM public.ops_workflows() o, unnest(o.final) AS f;

  -- Theo ngày, từ sổ ghi nhận (api.ledger đã lọc theo đơn vị của người gọi).
  SELECT json_agg(json_build_object('day', d.day, 'new', coalesce(n.new, 0), 'finished', coalesce(n.finished, 0),
                                    'events', coalesce(n.events, 0)) ORDER BY d.day)
  INTO v_daily
  FROM (SELECT g::date AS day FROM generate_series(v_from, v_today, interval '1 day') AS g) d
  LEFT JOIN (
    SELECT (l.created_at AT TIME ZONE v_tz)::date AS day,
           count(*) FILTER (WHERE l.action = 'submitted') AS new,
           count(*) FILTER (WHERE l.action = ANY (v_final)) AS finished,
           count(*) AS events
    FROM api.ledger l WHERE l.created_at >= v_start GROUP BY 1
  ) n ON n.day = d.day;

  -- Từng loại đối tượng có quy trình của các gói đơn vị đang dùng: trạng thái hiện tại (bảng ảo của gói, RLS của
  -- gói quyết định thấy gì), quá hạn (cột overdue nếu có), thời gian từ lúc gửi tới lúc xong (sổ ghi nhận).
  -- Quản trị hệ thống không đọc dữ liệu nghiệp vụ của đơn vị (RLS của gói), nên chỉ có bảng so sánh các đơn vị.
  FOR w IN SELECT * FROM public.ops_workflows() WHERE NOT v_admin LOOP
    BEGIN
      SELECT EXISTS (SELECT 1 FROM information_schema.columns
                      WHERE table_schema = 'api' AND table_name = w.view_name AND column_name = 'overdue')
      INTO v_overdue_col;
      EXECUTE format($q$
        WITH v AS (SELECT id::text AS id, status::text AS status%s FROM api.%I),
        s AS (SELECT status, count(*) AS n FROM v GROUP BY status),
        lt AS (
          SELECT extract(epoch FROM min(l.created_at) FILTER (WHERE l.action = ANY ($1))
                                  - min(l.created_at) FILTER (WHERE l.action = 'submitted')) / 3600 AS hours
          FROM api.ledger l JOIN v ON v.id = l.ref_id
          GROUP BY l.ref_id
          HAVING min(l.created_at) FILTER (WHERE l.action = ANY ($1)) >= $2)
        SELECT json_build_object(
          'module', $3, 'name', $4, 'label', $5,
          'total', (SELECT count(*) FROM v),
          'open', (SELECT count(*) FROM v WHERE NOT (status = ANY ($1))),
          'overdue', %s,
          'avg_hours', (SELECT round(avg(hours)::numeric, 1) FROM lt WHERE hours >= 0),
          'finished_in_period', (SELECT count(*) FROM lt),
          'by_status', coalesce((SELECT json_agg(json_build_object('status', status, 'count', n,
                                  'final', status = ANY ($1)) ORDER BY n DESC, status) FROM s), '[]'::json))
      $q$,
        CASE WHEN v_overdue_col THEN ', coalesce(overdue, false) AS overdue' ELSE '' END,
        w.view_name,
        CASE WHEN v_overdue_col THEN '(SELECT count(*) FROM v WHERE overdue)' ELSE 'NULL::bigint' END)
      INTO r USING w.final, v_start, w.module, w.name, w.label;
      v_resources := v_resources || r;
    EXCEPTION WHEN undefined_table OR undefined_column OR insufficient_privilege THEN
      NULL;   -- gói khai báo bảng ảo chưa có hoặc người gọi không được đọc: bỏ qua loại này
    END;
  END LOOP;

  -- So sánh các đơn vị: chỉ quản trị hệ thống.
  IF v_admin THEN
    SELECT json_agg(json_build_object('tenant_code', t.code, 'name', t.name, 'status', t.status,
             'new', coalesce(x.new, 0), 'finished', coalesce(x.finished, 0), 'events', coalesce(x.events, 0),
             'last_at', x.last_at) ORDER BY coalesce(x.events, 0) DESC, t.code)
    INTO v_tenants
    FROM api.tenants t
    LEFT JOIN (
      SELECT l.tenant_code, count(*) FILTER (WHERE l.action = 'submitted') AS new,
             count(*) FILTER (WHERE l.action = ANY (v_final)) AS finished, count(*) AS events,
             max(l.created_at) AS last_at
      FROM api.ledger l WHERE l.created_at >= v_start GROUP BY l.tenant_code
    ) x ON x.tenant_code = t.code;
  END IF;

  RETURN json_build_object(
    'generated_at', now(), 'days', v_days, 'from', v_from, 'to', v_today, 'timezone', v_tz,
    'scope', CASE WHEN v_admin THEN 'system' ELSE 'tenant' END, 'tenant_code', v_tenant,
    'totals', json_build_object(
      'new', (SELECT coalesce(sum((e ->> 'new')::int), 0) FROM json_array_elements(v_daily) e),
      'finished', (SELECT coalesce(sum((e ->> 'finished')::int), 0) FROM json_array_elements(v_daily) e),
      'events', (SELECT coalesce(sum((e ->> 'events')::int), 0) FROM json_array_elements(v_daily) e),
      'open', (SELECT coalesce(sum((x ->> 'open')::int), 0) FROM unnest(v_resources) x),
      'overdue', (SELECT coalesce(sum((x ->> 'overdue')::int), 0) FROM unnest(v_resources) x)),
    'daily', coalesce(v_daily, '[]'::json),
    'resources', array_to_json(v_resources),
    'tenants', v_tenants);
END $$;

REVOKE ALL ON FUNCTION api.ops_summary(int), api.ops_widgets() FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT EXECUTE ON FUNCTION api.ops_summary(int), api.ops_widgets(), public.ops_timezone(), public.ops_workflows()
      TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
