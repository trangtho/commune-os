-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Gói "quan-ly-thiet-bi" (Giám sát hạ tầng thông minh mô phỏng). Khung do make module-create sinh: một loại đề nghị, nhân viên gửi, lãnh đạo đơn vị duyệt
-- theo sơ đồ bpmn/quan-ly-thiet-bi.bpmn20.xml. Đổi tên cột, thêm bước, thêm vai trò theo nghiệp vụ của bạn.
-- Chỉ dùng phần dùng chung của lõi (không đọc ghi bảng của gói khác):
--   * public.tenants, public.require_module('quan-ly-thiet-bi'), public.tenant_has_module(): người của đơn vị đã bật gói;
--   * public.has_role(), public.current_staff_id(), public.current_staff_name(): thông tin trong token Keycloak;
--   * public.is_workflow_call(): chỉ dịch vụ điều phối (/workflow) được đổi trạng thái;
--   * public.ledger_record(): sổ ghi nhận không sửa được, chuỗi riêng của từng đơn vị.
-- Dữ liệu nằm trong schema riêng "quan_ly_thiet_bi"; API (PostgREST) là bảng ảo, hàm trong schema "api".
-- Chạy lại nhiều lần không lỗi (db-setup chạy mỗi lần make up).

SET client_min_messages = warning;

CREATE SCHEMA IF NOT EXISTS quan_ly_thiet_bi;
REVOKE ALL ON SCHEMA quan_ly_thiet_bi FROM PUBLIC;

CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.items (
  id           text PRIMARY KEY CHECK (id ~ '^QLTB-[0-9]{8}-[0-9A-F]{6}$'),
  tenant_id    uuid NOT NULL REFERENCES public.tenants(id),
  staff_id     text NOT NULL,                       -- sub của Keycloak
  staff_name   text NOT NULL,
  title        text NOT NULL CHECK (length(btrim(title)) BETWEEN 3 AND 200),
  detail       text CHECK (detail IS NULL OR length(detail) <= 2000),
  status       text NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted', 'acknowledged', 'assigned', 'resolved', 'approved', 'rejected')),
  device_id    text,
  decided_by   text,
  decided_note text CHECK (decided_note IS NULL OR length(decided_note) <= 500),
  created_at   timestamptz NOT NULL DEFAULT now(),
  decided_at   timestamptz
);
CREATE INDEX IF NOT EXISTS items_tenant_status ON quan_ly_thiet_bi.items (tenant_id, status);

-- Cách ly ở cơ sở dữ liệu: chỉ thấy đề nghị của đơn vị mình (đang hoạt động, đã bật gói quan-ly-thiet-bi);
-- nhân viên thấy đề nghị của chính mình, lãnh đạo (leader) thấy mọi đề nghị của đơn vị.
ALTER TABLE quan_ly_thiet_bi.items ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS items_doc ON quan_ly_thiet_bi.items;
CREATE POLICY items_doc ON quan_ly_thiet_bi.items FOR SELECT
  USING (tenant_id = (SELECT t.id FROM public.tenants t
                      WHERE t.code = public.current_tenant_code() AND t.status = 'active'
                        AND public.tenant_has_module(t.id, 'quan-ly-thiet-bi'))
         AND (public.has_role('leader') OR staff_id = public.current_staff_id()));

DROP VIEW IF EXISTS api.quan_ly_thiet_bi_items;
CREATE VIEW api.quan_ly_thiet_bi_items WITH (security_invoker = true) AS
SELECT i.id, t.code AS tenant_code, i.staff_name, i.title, i.detail, i.status,
       i.decided_by, i.decided_note, i.created_at, i.decided_at
FROM quan_ly_thiet_bi.items i JOIN public.tenants t ON t.id = i.tenant_id;

-- Nhân viên (hoặc lãnh đạo) gửi đề nghị: POST /rest/rpc/quan_ly_thiet_bi_item_create {"title": "...", "detail": "..."}.
CREATE OR REPLACE FUNCTION api.quan_ly_thiet_bi_item_create(title text, detail text DEFAULT NULL)
RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_code   text := public.require_module('quan-ly-thiet-bi');
  v_tenant uuid := (SELECT id FROM tenants WHERE code = v_code);
  v_id     text := 'QLTB-' || to_char(now(), 'YYYYMMDD') || '-' || upper(encode(gen_random_bytes(3), 'hex'));
  v_row    quan_ly_thiet_bi.items;
BEGIN
  IF length(btrim(coalesce(title, ''))) NOT BETWEEN 3 AND 200 THEN
    RAISE EXCEPTION 'Tiêu đề từ 3 đến 200 ký tự' USING ERRCODE = '22023';
  END IF;
  IF length(coalesce(detail, '')) > 2000 THEN
    RAISE EXCEPTION 'Nội dung tối đa 2000 ký tự' USING ERRCODE = '22023';
  END IF;
  INSERT INTO quan_ly_thiet_bi.items (id, tenant_id, staff_id, staff_name, title, detail)
  VALUES (v_id, v_tenant, public.current_staff_id(), public.current_staff_name(), btrim(title), nullif(btrim(detail), ''))
  RETURNING * INTO v_row;
  PERFORM public.ledger_record(v_tenant, v_id, 'submitted', v_row.staff_name, v_row.title, v_row.created_at);
  RETURN json_build_object('id', v_row.id, 'status', v_row.status, 'title', v_row.title);
END $$;

-- Duyệt theo sơ đồ BPMN quan-ly-thiet-bi-duyet; chỉ dịch vụ điều phối gọi được (POST /workflow/quan-ly-thiet-bi/<mã>/actions).
--   submitted → acknowledged → assigned → resolved → approved/rejected. Roles checked in DB, not only UI.
CREATE OR REPLACE FUNCTION api.quan_ly_thiet_bi_item_status(item_id text, status text, note text DEFAULT NULL)
RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_code     text;
  v_row      quan_ly_thiet_bi.items;
  v_note     text := nullif(btrim(coalesce(note, '')), '');
  v_expected text := nullif(current_setting('request.headers', true), '')::json ->> 'x-workflow-expected-status';
  v_actor    text := public.current_staff_name();
BEGIN
  IF NOT public.is_workflow_call() THEN
    RAISE EXCEPTION 'Duyệt phải đi qua động cơ quy trình (/workflow)' USING ERRCODE = '42501';
  END IF;
  v_code := public.require_module('quan-ly-thiet-bi');
  SELECT i.* INTO v_row FROM quan_ly_thiet_bi.items i JOIN tenants t ON t.id = i.tenant_id
   WHERE i.id = item_id AND t.code = v_code FOR UPDATE OF i;
  IF v_row.id IS NULL THEN
    RAISE EXCEPTION 'Không tìm thấy đề nghị %', item_id USING ERRCODE = 'PT404';
  END IF;
  IF v_expected IS NOT NULL AND v_expected <> v_row.status THEN
    RAISE EXCEPTION 'Trạng thái đã thay đổi; vui lòng tải lại' USING ERRCODE = 'PT409';
  END IF;
  IF NOT ((v_row.status='submitted' AND status='acknowledged') OR
          (v_row.status='acknowledged' AND status='assigned') OR
          (v_row.status='assigned' AND status='resolved') OR
          (v_row.status='resolved' AND status='approved') OR
          (v_row.status IN ('submitted','acknowledged','assigned','resolved') AND status='rejected')) THEN
    RAISE EXCEPTION 'Bước không hợp lệ' USING ERRCODE='PT409';
  END IF;
  IF status IN ('assigned','approved','rejected') THEN
    IF NOT public.has_role('leader') OR v_row.staff_id=public.current_staff_id() THEN
      RAISE EXCEPTION 'Lãnh đạo khác người gửi mới được phân công/xác minh' USING ERRCODE='42501';
    END IF;
  ELSE
    IF NOT public.has_role('officer') OR (v_row.device_id IS NULL AND v_row.staff_id<>public.current_staff_id()) THEN
      RAISE EXCEPTION 'Cán bộ có quyền mới được tiếp nhận/khắc phục' USING ERRCODE='42501';
    END IF;
  END IF;
  IF status IN ('resolved','rejected') AND v_note IS NULL THEN
    RAISE EXCEPTION 'Cần ghi kết quả xử lý hoặc lý do từ chối' USING ERRCODE='22023';
  END IF;
  -- The real sensor pipeline (simulated source) must report recovery before approval.
  IF status='approved' AND v_row.device_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM quan_ly_thiet_bi.devices d JOIN quan_ly_thiet_bi.device_config c USING(tenant_id,device_id)
    WHERE d.tenant_id=v_row.tenant_id AND d.device_id=v_row.device_id AND c.enabled
      AND d.value<c.threshold AND d.measured_at>d.last_seen-interval '2 minutes'
      AND d.last_seen>=now()-make_interval(secs=>greatest(60,c.interval_seconds*3))
  ) THEN RAISE EXCEPTION 'Thiết bị chưa phục hồi, chưa thể xác nhận' USING ERRCODE='PT409'; END IF;
  UPDATE quan_ly_thiet_bi.items i SET status = quan_ly_thiet_bi_item_status.status, decided_by = v_actor, decided_note = v_note, decided_at = now()
   WHERE i.id = v_row.id RETURNING * INTO v_row;
  PERFORM public.ledger_record(v_row.tenant_id, v_row.id, v_row.status, v_actor, v_note, v_row.decided_at);
  RETURN json_build_object('id', v_row.id, 'status', v_row.status, 'decided_by', v_row.decided_by);
END $$;

COMMENT ON VIEW api.quan_ly_thiet_bi_items IS
  'Giám sát hạ tầng thông minh mô phỏng: đề nghị của đơn vị. Nhân viên thấy đề nghị của mình, lãnh đạo thấy mọi đề nghị (RLS).';
COMMENT ON FUNCTION api.quan_ly_thiet_bi_item_create(text, text) IS
  'Giám sát hạ tầng thông minh mô phỏng: gửi đề nghị (title, detail). Duyệt qua POST /workflow/quan-ly-thiet-bi/<mã>/actions.';
COMMENT ON FUNCTION api.quan_ly_thiet_bi_item_status(text, text, text) IS
  'Giám sát hạ tầng thông minh mô phỏng: đổi trạng thái đề nghị; chỉ dịch vụ điều phối gọi được.';

REVOKE ALL ON FUNCTION api.quan_ly_thiet_bi_item_create(text, text), api.quan_ly_thiet_bi_item_status(text, text, text) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT USAGE ON SCHEMA quan_ly_thiet_bi TO "commune-app";
    GRANT SELECT ON quan_ly_thiet_bi.items TO "commune-app";
    GRANT SELECT ON api.quan_ly_thiet_bi_items TO "commune-app";
    GRANT EXECUTE ON FUNCTION api.quan_ly_thiet_bi_item_create(text, text), api.quan_ly_thiet_bi_item_status(text, text, text) TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
