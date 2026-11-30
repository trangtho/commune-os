-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Ví dụ gói nghiệp vụ doanh nghiệp chạy trên cùng lõi CommuneOS: đơn nghỉ phép.
-- Không sửa bảng nào của lõi hay của gói nghiệp vụ xã; chỉ dùng phần dùng chung của lõi:
--   * đơn vị (tenants) và token Keycloak: tenant_id = mã đơn vị, vai trò leader (giám đốc), officer (nhân viên);
--   * vai trò riêng của gói "doanh-nghiep:truong-phong" (module.json "roles"; lãnh đạo gán qua dịch vụ tài khoản);
--   * public.require_module('doanh-nghiep') (người của đơn vị đã bật gói này), public.has_role(),
--     public.tenant_has_module(), public.current_staff_id(), public.current_staff_name();
--   * public.is_workflow_call(): chỉ dịch vụ điều phối (/workflow) được đổi trạng thái đơn;
--   * public.ledger_record(): ghi sổ ghi nhận không sửa được, chuỗi riêng của từng đơn vị.
-- Dữ liệu nằm trong schema riêng "nghi_phep"; API (PostgREST) là các bảng ảo, hàm trong schema "api".
-- Nạp: liệt kê "doanh-nghiep" trong COMMUNEOS_MODULES (mặc định có), db-setup chạy tệp này (chạy lại nhiều lần không lỗi).

SET client_min_messages = warning;

CREATE SCHEMA IF NOT EXISTS nghi_phep;
REVOKE ALL ON SCHEMA nghi_phep FROM PUBLIC;

CREATE TABLE IF NOT EXISTS nghi_phep.don (
  id           text PRIMARY KEY CHECK (id ~ '^NP-[0-9]{8}-[0-9A-F]{6}$'),
  tenant_id    uuid NOT NULL REFERENCES public.tenants(id),
  staff_id     text NOT NULL,                       -- sub của Keycloak
  staff_name   text NOT NULL,
  from_date    date NOT NULL,
  to_date      date NOT NULL,
  reason       text NOT NULL CHECK (length(btrim(reason)) BETWEEN 3 AND 500),
  status       text NOT NULL DEFAULT 'submitted',
  decided_by   text,
  decided_note text CHECK (decided_note IS NULL OR length(decided_note) <= 500),
  created_at   timestamptz NOT NULL DEFAULT now(),
  decided_at   timestamptz,
  CHECK (to_date >= from_date AND to_date - from_date < 60)
);
CREATE INDEX IF NOT EXISTS don_tenant_status ON nghi_phep.don (tenant_id, status);
-- Hai bước duyệt: trưởng phòng (vai trò của gói "doanh-nghiep:truong-phong") rồi giám đốc (leader).
ALTER TABLE nghi_phep.don ADD COLUMN IF NOT EXISTS dept_approved_by text;
ALTER TABLE nghi_phep.don ADD COLUMN IF NOT EXISTS dept_approved_at timestamptz;
ALTER TABLE nghi_phep.don DROP CONSTRAINT IF EXISTS don_status_check;
ALTER TABLE nghi_phep.don ADD CONSTRAINT don_status_check CHECK (status IN ('submitted', 'dept_approved', 'approved', 'rejected'));
-- Loại đơn nghỉ phép: danh mục cấu hình của gói (mục "catalogs" của module.json), quản trị hệ thống thêm, sửa và bật cho
-- từng đơn vị trong bảng quản trị (trang dựng sẵn của lõi). Đơn ghi loại thì phải là loại đơn vị đã bật, không quá số
-- ngày tối đa của loại.
CREATE TABLE IF NOT EXISTS nghi_phep.loai (
  code     text PRIMARY KEY CHECK (code ~ '^[a-z][a-z0-9-]{1,40}$'),
  title    text NOT NULL CHECK (length(btrim(title)) BETWEEN 2 AND 120),
  max_days int  NOT NULL CHECK (max_days BETWEEN 1 AND 60),
  paid     boolean NOT NULL DEFAULT true,
  active   boolean NOT NULL DEFAULT true
);
CREATE TABLE IF NOT EXISTS nghi_phep.loai_don_vi (
  tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  loai_code text NOT NULL REFERENCES nghi_phep.loai(code),
  PRIMARY KEY (tenant_id, loai_code)
);
INSERT INTO nghi_phep.loai (code, title, max_days, paid) VALUES
  ('phep-nam', 'Nghỉ phép năm', 12, true),
  ('nghi-om', 'Nghỉ ốm', 30, true),
  ('viec-rieng', 'Việc riêng không lương', 5, false)
ON CONFLICT (code) DO NOTHING;
ALTER TABLE nghi_phep.don ADD COLUMN IF NOT EXISTS loai_code text REFERENCES nghi_phep.loai(code);

-- Đánh dấu ưu tiên (tác tử "uu-tien-don-sap-nghi" đề xuất, người duyệt đồng ý).
ALTER TABLE nghi_phep.don ADD COLUMN IF NOT EXISTS escalated_at timestamptz;
ALTER TABLE nghi_phep.don ADD COLUMN IF NOT EXISTS escalated_by text;

-- Cách ly ở cơ sở dữ liệu: chỉ thấy đơn của đơn vị mình (đơn vị đang hoạt động, đã bật gói doanh-nghiep);
-- nhân viên chỉ thấy đơn của chính mình; giám đốc và trưởng phòng (vai trò của gói) thấy mọi đơn của đơn vị.
ALTER TABLE nghi_phep.don ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS don_doc ON nghi_phep.don;
CREATE POLICY don_doc ON nghi_phep.don FOR SELECT
  USING (tenant_id = (SELECT t.id FROM public.tenants t
                      WHERE t.code = public.current_tenant_code() AND t.status = 'active'
                        AND public.tenant_has_module(t.id, 'doanh-nghiep'))
         AND (public.has_role('leader') OR public.has_role('doanh-nghiep:truong-phong')
              OR staff_id = public.current_staff_id()));

DROP VIEW IF EXISTS api.leave_requests;
CREATE VIEW api.leave_requests WITH (security_invoker = true) AS
SELECT d.id, t.code AS tenant_code, d.staff_name, d.from_date, d.to_date,
       (d.to_date - d.from_date + 1) AS days, d.reason, d.status, d.dept_approved_by, d.dept_approved_at,
       d.decided_by, d.decided_note, d.created_at, d.decided_at, d.escalated_at, d.escalated_by,
       d.loai_code AS leave_type, l.title AS leave_type_title
FROM nghi_phep.don d JOIN public.tenants t ON t.id = d.tenant_id
LEFT JOIN nghi_phep.loai l ON l.code = d.loai_code;

-- Nhân viên (hoặc giám đốc) nộp đơn, có thể ghi loại đơn (leave_type) đơn vị đã bật. Trả về đơn vừa tạo.
DROP FUNCTION IF EXISTS api.leave_request_create(date, date, text);
CREATE OR REPLACE FUNCTION api.leave_request_create(from_date date, to_date date, reason text, leave_type text DEFAULT NULL)
RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_code   text := public.require_module('doanh-nghiep');
  v_tenant uuid := (SELECT id FROM tenants WHERE code = v_code);
  v_id     text := 'NP-' || to_char(now(), 'YYYYMMDD') || '-' || upper(encode(gen_random_bytes(3), 'hex'));
  v_row    nghi_phep.don;
  v_type   nghi_phep.loai;
BEGIN
  IF nullif(leave_type, '') IS NOT NULL THEN
    SELECT l.* INTO v_type FROM nghi_phep.loai l JOIN nghi_phep.loai_don_vi u ON u.loai_code = l.code AND u.tenant_id = v_tenant
     WHERE l.code = leave_type AND l.active;
    IF v_type.code IS NULL THEN
      RAISE EXCEPTION 'Đơn vị chưa dùng loại đơn %', leave_type USING ERRCODE = '22023';
    END IF;
    IF to_date - from_date + 1 > v_type.max_days THEN
      RAISE EXCEPTION '% tối đa % ngày', v_type.title, v_type.max_days USING ERRCODE = '22023';
    END IF;
  END IF;
  IF from_date IS NULL OR to_date IS NULL OR to_date < from_date OR to_date - from_date >= 60 THEN
    RAISE EXCEPTION 'Ngày nghỉ không hợp lệ (đến ngày phải sau từ ngày, tối đa 60 ngày)' USING ERRCODE = '22023';
  END IF;
  IF length(btrim(coalesce(reason, ''))) NOT BETWEEN 3 AND 500 THEN
    RAISE EXCEPTION 'Lý do nghỉ từ 3 đến 500 ký tự' USING ERRCODE = '22023';
  END IF;
  INSERT INTO nghi_phep.don (id, tenant_id, staff_id, staff_name, from_date, to_date, reason, loai_code)
  VALUES (v_id, v_tenant, public.current_staff_id(), public.current_staff_name(), from_date, to_date, btrim(reason), v_type.code)
  RETURNING * INTO v_row;
  PERFORM public.ledger_record(v_tenant, v_id, 'submitted', v_row.staff_name, v_row.reason, v_row.created_at);
  RETURN json_build_object('id', v_row.id, 'status', v_row.status, 'from_date', v_row.from_date, 'to_date', v_row.to_date);
END $$;

-- Duyệt hai bước, theo sơ đồ BPMN duyet-nghi-phep. Chỉ dịch vụ điều phối gọi được
-- (POST /workflow/leave-requests/<mã>/actions), nên mọi bước đều đi qua sơ đồ.
--   submitted     → dept_approved | rejected : trưởng phòng (vai trò "doanh-nghiep:truong-phong") hoặc giám đốc
--   dept_approved → approved | rejected      : giám đốc (leader)
-- Không đồng ý phải ghi lý do; không ai tự duyệt đơn của mình.
CREATE OR REPLACE FUNCTION api.set_leave_request_status(request_id text, status text, note text DEFAULT NULL)
RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_code     text;
  v_row      nghi_phep.don;
  v_note     text := nullif(btrim(coalesce(note, '')), '');
  v_expected text := nullif(current_setting('request.headers', true), '')::json ->> 'x-workflow-expected-status';
  v_actor    text := public.current_staff_name();
  v_leader   boolean := public.has_role('leader');
BEGIN
  IF NOT public.is_workflow_call() THEN
    RAISE EXCEPTION 'Duyệt đơn phải đi qua động cơ quy trình (/workflow)' USING ERRCODE = '42501';
  END IF;
  v_code := public.require_module('doanh-nghiep');
  SELECT d.* INTO v_row FROM nghi_phep.don d JOIN tenants t ON t.id = d.tenant_id
   WHERE d.id = request_id AND t.code = v_code FOR UPDATE OF d;
  IF v_row.id IS NULL THEN
    RAISE EXCEPTION 'Không tìm thấy đơn %', request_id USING ERRCODE = 'P0002';
  END IF;
  IF v_expected IS NOT NULL AND v_expected <> v_row.status THEN
    RAISE EXCEPTION 'Trạng thái đơn đã thay đổi; vui lòng tải lại' USING ERRCODE = 'PT409';
  END IF;
  IF v_row.status = 'submitted' THEN
    IF status NOT IN ('dept_approved', 'rejected') THEN
      RAISE EXCEPTION 'Đơn đang chờ trưởng phòng duyệt' USING ERRCODE = 'PT409';
    END IF;
    IF NOT (public.has_role('doanh-nghiep:truong-phong') OR v_leader) THEN
      RAISE EXCEPTION 'Chỉ trưởng phòng hoặc giám đốc duyệt bước này' USING ERRCODE = '42501';
    END IF;
  ELSIF v_row.status = 'dept_approved' THEN
    IF status NOT IN ('approved', 'rejected') THEN
      RAISE EXCEPTION 'Đơn đang chờ giám đốc duyệt' USING ERRCODE = 'PT409';
    END IF;
    IF NOT v_leader THEN
      RAISE EXCEPTION 'Chỉ giám đốc duyệt bước này' USING ERRCODE = '42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'Đơn đã được xử lý' USING ERRCODE = 'PT409';
  END IF;
  IF status = 'rejected' AND v_note IS NULL THEN
    RAISE EXCEPTION 'Không đồng ý thì phải ghi lý do' USING ERRCODE = '22023';
  END IF;
  IF v_row.staff_id = public.current_staff_id() THEN
    RAISE EXCEPTION 'Không tự duyệt đơn của chính mình' USING ERRCODE = '42501';
  END IF;
  IF status = 'dept_approved' THEN
    UPDATE nghi_phep.don d SET status = 'dept_approved', dept_approved_by = v_actor, dept_approved_at = now()
     WHERE d.id = v_row.id RETURNING * INTO v_row;
    PERFORM public.ledger_record(v_row.tenant_id, v_row.id, v_row.status, v_actor, v_note, v_row.dept_approved_at);
    RETURN json_build_object('id', v_row.id, 'status', v_row.status, 'dept_approved_by', v_row.dept_approved_by);
  END IF;
  UPDATE nghi_phep.don d SET status = set_leave_request_status.status, decided_by = v_actor,
         decided_note = v_note, decided_at = now()
   WHERE d.id = v_row.id RETURNING * INTO v_row;
  PERFORM public.ledger_record(v_row.tenant_id, v_row.id, v_row.status, v_actor, v_note, v_row.decided_at);
  RETURN json_build_object('id', v_row.id, 'status', v_row.status, 'decided_by', v_row.decided_by);
END $$;

COMMENT ON VIEW api.leave_requests IS
  'Ví dụ doanh nghiệp: đơn nghỉ phép. Nhân viên thấy đơn của mình, giám đốc thấy mọi đơn của đơn vị (RLS).';
COMMENT ON FUNCTION api.leave_request_create(date, date, text, text) IS
  'Ví dụ doanh nghiệp: nộp đơn nghỉ phép (from_date, to_date, reason). Duyệt qua POST /workflow/leave-requests/<mã>/actions.';
COMMENT ON FUNCTION api.set_leave_request_status(text, text, text) IS
  'Ví dụ doanh nghiệp: đổi trạng thái đơn; chỉ dịch vụ điều phối gọi được. Bước 1 trưởng phòng (doanh-nghiep:truong-phong) hoặc giám đốc, bước 2 giám đốc.';

-- Trung tâm điều hành (mục "stats" của module.json): số ngày nghỉ đã duyệt theo tháng bắt đầu nghỉ, trong p_days ngày
-- gần nhất. Chạy bằng quyền người gọi trên api.leave_requests nên RLS quyết định thấy gì (giám đốc: cả đơn vị).
CREATE OR REPLACE FUNCTION api.leave_stats_days_by_month(p_days int DEFAULT 30) RETURNS json
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce(json_agg(json_build_object('label', to_char(m, 'MM/YYYY'), 'value', n) ORDER BY m), '[]'::json)
  FROM (SELECT date_trunc('month', r.from_date)::date AS m, sum(r.days) AS n
        FROM api.leave_requests r
        WHERE r.status = 'approved'
          AND r.from_date >= (now() AT TIME ZONE public.ops_timezone())::date
                             - (least(greatest(coalesce(p_days, 30), 1), 366) - 1)
        GROUP BY 1) x
$$;
COMMENT ON FUNCTION api.leave_stats_days_by_month(int) IS
  'Ví dụ doanh nghiệp, Trung tâm điều hành: số ngày nghỉ đã duyệt theo tháng trong p_days ngày gần nhất. Trả [{label, value}].';

-- Danh mục "Loại đơn nghỉ phép" (mục "catalogs"): quản trị hệ thống thấy mọi loại kèm các đơn vị đã bật; người của
-- đơn vị chỉ thấy loại đơn vị mình dùng.
CREATE OR REPLACE VIEW api.leave_types AS
SELECT l.code, l.title, l.max_days, l.paid, l.active,
       ARRAY(SELECT t.code FROM nghi_phep.loai_don_vi u JOIN public.tenants t ON t.id = u.tenant_id
              WHERE u.loai_code = l.code AND (public.is_sys_admin() OR t.code = public.current_tenant_code())
              ORDER BY t.code) AS enabled_tenants
FROM nghi_phep.loai l
WHERE public.is_sys_admin()
   OR (l.active AND EXISTS (SELECT 1 FROM nghi_phep.loai_don_vi u JOIN public.tenants t ON t.id = u.tenant_id
                             WHERE u.loai_code = l.code AND t.code = public.current_tenant_code()))
ORDER BY l.title;

CREATE OR REPLACE FUNCTION api.leave_type_save(p_data jsonb) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE r nghi_phep.loai;
BEGIN
  IF NOT public.is_sys_admin() THEN
    RAISE EXCEPTION 'Chỉ quản trị hệ thống sửa danh mục loại đơn' USING ERRCODE = '42501';
  END IF;
  INSERT INTO nghi_phep.loai (code, title, max_days, paid, active)
  VALUES (p_data ->> 'code', btrim(p_data ->> 'title'), (p_data ->> 'max_days')::int,
          coalesce((p_data ->> 'paid')::boolean, true), coalesce((p_data ->> 'active')::boolean, true))
  ON CONFLICT (code) DO UPDATE SET title = EXCLUDED.title, max_days = EXCLUDED.max_days, paid = EXCLUDED.paid,
    active = EXCLUDED.active
  RETURNING * INTO r;
  RETURN row_to_json(r);
EXCEPTION WHEN check_violation OR not_null_violation OR invalid_text_representation THEN
  RAISE EXCEPTION 'Mã chữ thường không dấu (2–41 ký tự), tên 2–120 ký tự, số ngày tối đa từ 1 đến 60' USING ERRCODE = '22023';
END $$;

CREATE OR REPLACE FUNCTION api.leave_type_set_tenant(p_tenant text, p_key text, p_enabled boolean) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_tenant uuid;
BEGIN
  IF NOT public.is_sys_admin() THEN
    RAISE EXCEPTION 'Chỉ quản trị hệ thống bật loại đơn cho đơn vị' USING ERRCODE = '42501';
  END IF;
  SELECT id INTO v_tenant FROM public.tenants WHERE code = p_tenant;
  IF v_tenant IS NULL OR NOT public.tenant_has_module(v_tenant, 'doanh-nghiep') THEN
    RAISE EXCEPTION 'Đơn vị % chưa dùng gói doanh nghiệp', p_tenant USING ERRCODE = '22023';
  END IF;
  IF coalesce(p_enabled, false) THEN
    INSERT INTO nghi_phep.loai_don_vi (tenant_id, loai_code) VALUES (v_tenant, p_key) ON CONFLICT DO NOTHING;
  ELSE
    DELETE FROM nghi_phep.loai_don_vi WHERE tenant_id = v_tenant AND loai_code = p_key;
  END IF;
  RETURN json_build_object('tenant', p_tenant, 'key', p_key, 'enabled', coalesce(p_enabled, false));
EXCEPTION WHEN foreign_key_violation THEN
  RAISE EXCEPTION 'Không có loại đơn %', p_key USING ERRCODE = '22023';
END $$;

COMMENT ON VIEW api.leave_types IS 'Ví dụ doanh nghiệp, danh mục loại đơn nghỉ phép (số ngày tối đa, có lương) và đơn vị đã bật.';
COMMENT ON FUNCTION api.leave_type_save(jsonb) IS 'Ví dụ doanh nghiệp: thêm hoặc sửa một loại đơn nghỉ phép (quản trị hệ thống).';
COMMENT ON FUNCTION api.leave_type_set_tenant(text, text, boolean) IS 'Ví dụ doanh nghiệp: bật, tắt một loại đơn cho đơn vị (quản trị hệ thống).';
-- Lần đầu có danh mục: bật mọi loại cho đơn vị đang dùng gói, để đơn vị cũ dùng ngay.
INSERT INTO nghi_phep.loai_don_vi (tenant_id, loai_code)
SELECT tm.tenant_id, l.code FROM public.tenant_modules tm CROSS JOIN nghi_phep.loai l
WHERE tm.module = 'doanh-nghiep' AND NOT EXISTS (SELECT 1 FROM nghi_phep.loai_don_vi)
ON CONFLICT DO NOTHING;

-- Tác tử AI có người duyệt (mục "agents" của module.json; cơ chế chung của lõi: core/db/init/14-tac-tu.sql).
-- Phát hiện: đơn chờ duyệt quá 24 giờ, còn tối đa 3 ngày nữa đến ngày nghỉ, chưa được ưu tiên. Hàm chạy bằng quyền hệ
-- thống (lõi gọi) nên tự lọc theo đơn vị p_tenant.
CREATE OR REPLACE FUNCTION api.leave_agent_pending(p_tenant text) RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH today AS (SELECT (now() AT TIME ZONE public.ops_timezone())::date AS d)
  SELECT coalesce(json_agg(json_build_object(
    'ref', x.id,
    'title', 'Ưu tiên duyệt đơn nghỉ phép ' || x.id || ' của ' || x.staff_name,
    'reason', 'Nghỉ từ ' || to_char(x.from_date, 'DD/MM/YYYY') || ' (còn ' || (x.from_date - today.d) || ' ngày), đang chờ '
              || CASE x.status WHEN 'submitted' THEN 'trưởng phòng' ELSE 'giám đốc' END || ' duyệt '
              || floor(extract(epoch FROM now() - coalesce(x.dept_approved_at, x.created_at)) / 3600)::int || ' giờ.',
    'params', json_build_object('request_id', x.id)) ORDER BY x.from_date, x.id), '[]'::json)
  FROM nghi_phep.don x JOIN public.tenants t ON t.id = x.tenant_id, today
  WHERE t.code = p_tenant AND x.status IN ('submitted', 'dept_approved') AND x.escalated_at IS NULL
    AND coalesce(x.dept_approved_at, x.created_at) < now() - interval '24 hours'
    AND x.from_date BETWEEN today.d AND today.d + 3
$$;

-- Hành động: đánh dấu ưu tiên. Giám đốc hoặc trưởng phòng của đơn vị đang dùng gói.
CREATE OR REPLACE FUNCTION api.leave_request_escalate(request_id text) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code text := public.require_staff();
BEGIN
  IF NOT (public.has_role('leader') OR public.has_role('doanh-nghiep:truong-phong')) THEN
    RAISE EXCEPTION 'Chỉ giám đốc hoặc trưởng phòng được ưu tiên đơn nghỉ phép' USING ERRCODE = '42501';
  END IF;
  UPDATE nghi_phep.don d SET escalated_at = now(), escalated_by = public.current_staff_name()
    FROM public.tenants t
   WHERE d.id = leave_request_escalate.request_id AND t.id = d.tenant_id AND t.code = v_code
     AND public.tenant_has_module(t.id, 'doanh-nghiep') AND d.status IN ('submitted', 'dept_approved');
  IF NOT FOUND THEN RAISE EXCEPTION 'Đơn không thuộc đơn vị của bạn hoặc đã được quyết định' USING ERRCODE = 'PT404'; END IF;
  RETURN json_build_object('request_id', request_id, 'escalated', true);
END $$;
COMMENT ON FUNCTION api.leave_agent_pending(text) IS
  'Ví dụ doanh nghiệp, tác tử AI: đơn nghỉ phép sắp tới ngày nghỉ mà còn chờ duyệt (chỉ lõi gọi khi chạy tác tử).';
COMMENT ON FUNCTION api.leave_request_escalate(text) IS
  'Ví dụ doanh nghiệp: đánh dấu ưu tiên một đơn nghỉ phép đang chờ duyệt (giám đốc hoặc trưởng phòng).';
REVOKE ALL ON FUNCTION api.leave_agent_pending(text), api.leave_request_escalate(text) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT EXECUTE ON FUNCTION api.leave_request_escalate(text) TO "commune-app";
  END IF;
END $$;

REVOKE ALL ON FUNCTION api.leave_type_save(jsonb), api.leave_type_set_tenant(text, text, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION api.leave_request_create(date, date, text, text),
  api.set_leave_request_status(text, text, text), api.leave_stats_days_by_month(int) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT USAGE ON SCHEMA nghi_phep TO "commune-app";
    GRANT SELECT ON nghi_phep.don TO "commune-app";
    GRANT SELECT ON api.leave_requests TO "commune-app";
    -- api.leave_requests (quyền người gọi) nối tên loại đơn; danh mục loại đơn không phải dữ liệu riêng của đơn vị.
    GRANT SELECT ON nghi_phep.loai TO "commune-app";
    GRANT SELECT ON api.leave_types TO "commune-app";
    GRANT EXECUTE ON FUNCTION api.leave_type_save(jsonb), api.leave_type_set_tenant(text, text, boolean) TO "commune-app";
    GRANT EXECUTE ON FUNCTION api.leave_request_create(date, date, text, text),
      api.set_leave_request_status(text, text, text), api.leave_stats_days_by_month(int) TO "commune-app";
  END IF;
END $$;

-- Nâng cấp bản cài đã có dữ liệu: bật gói cho đơn vị đã có đơn nghỉ phép. Chỉ chạy một lần (khi chưa đơn vị nào bật
-- gói này). Đơn vị tạo mới: quản trị chọn gói khi tạo (POST /accounts/tenants, "modules") hoặc bật ở bảng quản trị.
INSERT INTO tenant_modules (tenant_id, module)
SELECT DISTINCT d.tenant_id, 'doanh-nghiep' FROM nghi_phep.don d
WHERE NOT EXISTS (SELECT 1 FROM tenant_modules WHERE module = 'doanh-nghiep')
ON CONFLICT DO NOTHING;

NOTIFY pgrst, 'reload schema';
