-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Gói nghiệp vụ xã: tác tử AI có người duyệt (mục "agents" của module.json; cơ chế chung của lõi:
-- core/db/init/14-tac-tu.sql). Hàm phát hiện chạy bằng quyền hệ thống nên tự lọc theo đơn vị p_tenant; hàm hành
-- động là API của gói, chạy bằng quyền cán bộ duyệt.
-- Chạy lại nhiều lần không lỗi.

-- Ngày hôm nay theo múi giờ của lõi.
CREATE OR REPLACE FUNCTION public.xa_agent_today() RETURNS date
LANGUAGE sql STABLE SET search_path = public AS $$ SELECT (now() AT TIME ZONE public.ops_timezone())::date $$;

-- ===== 1. Gợi ý phân công =====
-- Hồ sơ đang mở, chưa giao cho ai, đã nộp quá 2 giờ → giao cho cán bộ đang ít hồ sơ mở nhất; nhiều hồ sơ thì chia
-- lần lượt theo thứ tự tải việc. Cán bộ ứng viên: người từng được giao hồ sơ của xã trong 180 ngày, hoặc có hồ sơ
-- cán bộ đang làm việc. Hành động: api.assign_dossier (chỉ lãnh đạo).
CREATE OR REPLACE FUNCTION api.xa_agent_unassigned(p_tenant text) RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH t AS (SELECT id FROM tenants WHERE code = p_tenant AND status = 'active'),
  pool AS (
    SELECT DISTINCT ON (staff_id) staff_id, staff_name FROM (
      SELECT a.assigned_staff_id AS staff_id, a.assigned_staff_name AS staff_name, a.updated_at AS seen
      FROM applications a JOIN t ON t.id = coalesce(a.receiving_tenant_id, a.tenant_id)
      WHERE a.assigned_staff_id IS NOT NULL AND coalesce(btrim(a.assigned_staff_name), '') <> ''
        AND a.updated_at > now() - interval '180 days'
      UNION ALL
      SELECT s.staff_id, s.full_name, s.updated_at FROM staff_profiles s WHERE s.tenant_code = p_tenant AND s.active
    ) x
    WHERE staff_id NOT IN (SELECT staff_id FROM staff_profiles WHERE tenant_code = p_tenant AND NOT active)
    ORDER BY staff_id, seen DESC),
  staff AS (
    SELECT p.staff_id, p.staff_name,
           (SELECT count(*) FROM applications a JOIN t ON t.id = coalesce(a.receiving_tenant_id, a.tenant_id)
             WHERE a.assigned_staff_id = p.staff_id AND a.status IN ('submitted', 'processing', 'supplement')) AS load,
           row_number() OVER (ORDER BY (SELECT count(*) FROM applications a
                                        JOIN t ON t.id = coalesce(a.receiving_tenant_id, a.tenant_id)
                                        WHERE a.assigned_staff_id = p.staff_id
                                          AND a.status IN ('submitted', 'processing', 'supplement')), p.staff_name) AS rn,
           count(*) OVER () AS n
    FROM pool p),
  open AS (
    SELECT a.id, pr.title AS procedure_title, a.submitted_at, a.due_at,
           row_number() OVER (ORDER BY a.due_at NULLS LAST, a.submitted_at) AS rn
    FROM applications a
    JOIN t ON t.id = coalesce(a.receiving_tenant_id, a.tenant_id)
    JOIN procedures pr ON pr.id = a.procedure_id
    WHERE a.status IN ('submitted', 'processing', 'supplement') AND a.assigned_staff_id IS NULL
      AND a.submitted_at < now() - interval '2 hours'
    ORDER BY a.due_at NULLS LAST, a.submitted_at LIMIT 20)
  SELECT coalesce(json_agg(json_build_object(
    'ref', o.id,
    'title', 'Giao hồ sơ ' || o.id || ' cho ' || s.staff_name,
    'reason', o.procedure_title || '. Chưa ai nhận sau ' ||
              greatest(1, floor(extract(epoch FROM now() - o.submitted_at) / 3600))::int || ' giờ'
              || coalesce(', hạn ' || to_char(o.due_at, 'DD/MM/YYYY'), '') || '. ' || s.staff_name
              || ' đang xử lý ' || s.load || ' hồ sơ, ít nhất trong xã.',
    'params', json_build_object('dossier_id', o.id, 'staff_id', s.staff_id, 'staff_name', s.staff_name))
    ORDER BY o.rn), '[]'::json)
  FROM open o JOIN staff s ON s.rn = (o.rn - 1) % s.n + 1
$$;

-- ===== 2. Nhắc hạn xử lý =====
-- Hồ sơ đang mở đã quá hạn hoặc đến hạn trong 1 ngày → gửi thông báo nhắc cho cán bộ đang giữ hồ sơ (chưa giao thì
-- cho mọi cán bộ xử lý của xã). Hành động: api.xa_agent_notify_due (cán bộ nào của xã cũng duyệt được).
CREATE OR REPLACE FUNCTION api.xa_agent_due(p_tenant text) RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH t AS (SELECT id FROM tenants WHERE code = p_tenant AND status = 'active'),
  due AS (
    SELECT a.id, pr.title AS procedure_title, a.due_at, a.assigned_staff_name, a.due_at - public.xa_agent_today() AS days
    FROM applications a
    JOIN t ON t.id = coalesce(a.receiving_tenant_id, a.tenant_id)
    JOIN procedures pr ON pr.id = a.procedure_id
    WHERE a.status IN ('submitted', 'processing', 'supplement') AND a.due_at IS NOT NULL
      AND a.due_at <= public.xa_agent_today() + 1
    ORDER BY a.due_at, a.id LIMIT 20)
  SELECT coalesce(json_agg(json_build_object(
    'ref', d.id,
    'title', 'Nhắc hạn hồ sơ ' || d.id || ' cho ' || coalesce(d.assigned_staff_name, 'cán bộ xử lý'),
    'reason', d.procedure_title || ', hạn ' || to_char(d.due_at, 'DD/MM/YYYY') || ' ('
              || CASE WHEN d.days < 0 THEN 'đã quá hạn ' || -d.days || ' ngày'
                      WHEN d.days = 0 THEN 'đến hạn hôm nay' ELSE 'đến hạn ngày mai' END || ').',
    'params', json_build_object('dossier_id', d.id))
    ORDER BY d.due_at, d.id), '[]'::json)
  FROM due d
$$;

CREATE OR REPLACE FUNCTION api.xa_agent_notify_due(dossier_id text) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code text := public.require_staff(); a record;
BEGIN
  SELECT ap.id, ap.assigned_staff_id, ap.due_at, pr.title INTO a
    FROM applications ap
    JOIN tenants t ON t.id = coalesce(ap.receiving_tenant_id, ap.tenant_id)
    JOIN procedures pr ON pr.id = ap.procedure_id
   WHERE ap.id = xa_agent_notify_due.dossier_id AND t.code = v_code
     AND ap.status IN ('submitted', 'processing', 'supplement');
  IF NOT FOUND THEN RAISE EXCEPTION 'Hồ sơ không thuộc xã của bạn hoặc đã kết thúc' USING ERRCODE = 'PT404'; END IF;
  INSERT INTO staff_notifications (tenant_code, recipient_staff_id, recipient_role, category, title, body, dossier_id)
  VALUES (v_code, a.assigned_staff_id, CASE WHEN a.assigned_staff_id IS NULL THEN 'officer' END, 'nhac-han',
          'Nhắc hạn hồ sơ ' || a.id,
          a.title || coalesce(', hạn ' || to_char(a.due_at, 'DD/MM/YYYY'), '') || '. Nhắc từ tác tử AI, '
            || public.current_staff_name() || ' đã duyệt.',
          a.id);
  RETURN json_build_object('dossier_id', a.id, 'notified', coalesce(a.assigned_staff_id, 'officer'));
END $$;

COMMENT ON FUNCTION api.xa_agent_unassigned(text) IS
  'Tác tử AI (gói xã): hồ sơ chưa phân công, gợi ý cán bộ ít việc nhất (chỉ lõi gọi khi chạy tác tử).';
COMMENT ON FUNCTION api.xa_agent_due(text) IS
  'Tác tử AI (gói xã): hồ sơ quá hạn hoặc sắp đến hạn (chỉ lõi gọi khi chạy tác tử).';
COMMENT ON FUNCTION api.xa_agent_notify_due(text) IS
  'Tác tử AI (gói xã): gửi thông báo nhắc hạn hồ sơ cho cán bộ đang giữ hồ sơ.';

-- Hàm phát hiện chỉ lõi gọi (api.system_run_agents chạy bằng quyền chủ sở hữu); không cấp cho vai trò nào.
REVOKE ALL ON FUNCTION public.xa_agent_today(), api.xa_agent_unassigned(text), api.xa_agent_due(text),
  api.xa_agent_notify_due(text) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT EXECUTE ON FUNCTION api.xa_agent_notify_due(text) TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
