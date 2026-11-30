-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Thông báo trong ứng dụng cho người của đơn vị, dùng chung cho mọi gói và cho tác tử AI (14-tac-tu.sql).
-- Gửi: api.notification_send (người của đơn vị gửi cho đơn vị mình: cả đơn vị, một vai trò, hoặc một người).
-- Đọc: bảng ảo api.notifications (RLS: đúng đơn vị, đúng người nhận), đánh dấu đã đọc bằng api.notification_read.
-- Ứng dụng nhận thay đổi theo thời gian thực qua kênh NOTIFY "core_notifications" (chỉ mang mã đơn vị, không nội dung).
-- Chạy lại nhiều lần không lỗi.

CREATE TABLE IF NOT EXISTS core_notifications (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_code        text NOT NULL,
  module             text NOT NULL DEFAULT 'core' CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  category           text NOT NULL DEFAULT 'chung' CHECK (category ~ '^[a-z][a-z0-9-]{0,40}$'),
  recipient_staff_id text,                      -- NULL: mọi người của đơn vị (lọc thêm theo vai trò nếu có)
  recipient_role     text CHECK (recipient_role IN ('leader', 'staff')),
  title              text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 200),
  body               text NOT NULL DEFAULT '' CHECK (length(body) <= 2000),
  ref_id             text CHECK (length(ref_id) <= 200),
  created_by         text,
  created_at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS core_notifications_tenant_idx ON core_notifications (tenant_code, created_at DESC);

CREATE TABLE IF NOT EXISTS core_notification_reads (
  notification_id uuid NOT NULL REFERENCES core_notifications(id) ON DELETE CASCADE,
  staff_id        text NOT NULL,
  read_at         timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (notification_id, staff_id)
);

ALTER TABLE core_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE core_notification_reads ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON core_notifications, core_notification_reads FROM PUBLIC;
DROP POLICY IF EXISTS core_notifications_recipient ON core_notifications;
CREATE POLICY core_notifications_recipient ON core_notifications FOR SELECT TO "commune-app"
  USING (tenant_code = public.current_tenant_code() AND public.current_staff_id() IS NOT NULL
     AND EXISTS (SELECT 1 FROM tenants t WHERE t.code = tenant_code AND t.status = 'active')
     AND (recipient_staff_id IS NULL OR recipient_staff_id = public.current_staff_id())
     AND (recipient_role IS NULL OR recipient_role = 'staff' OR public.has_role(recipient_role)));
DROP POLICY IF EXISTS core_notification_reads_own ON core_notification_reads;
CREATE POLICY core_notification_reads_own ON core_notification_reads FOR ALL TO "commune-app"
  USING (staff_id = public.current_staff_id()) WITH CHECK (staff_id = public.current_staff_id());

CREATE OR REPLACE VIEW api.notifications WITH (security_invoker = true) AS
SELECT n.id, n.module, n.category, n.title, n.body, n.ref_id, n.created_at,
       EXISTS (SELECT 1 FROM core_notification_reads r
               WHERE r.notification_id = n.id AND r.staff_id = public.current_staff_id()) AS is_read
FROM core_notifications n;

-- Gửi thông báo cho đơn vị của người gọi. p_role: 'leader' (lãnh đạo), 'staff' (mọi người) hoặc NULL; p_staff: một
-- người cụ thể (sub của Keycloak). p_module, p_category để ứng dụng phân loại.
CREATE OR REPLACE FUNCTION api.notification_send(
  p_title text, p_body text DEFAULT '', p_ref text DEFAULT NULL, p_role text DEFAULT NULL,
  p_staff text DEFAULT NULL, p_module text DEFAULT 'core', p_category text DEFAULT 'chung'
) RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code text := public.require_staff(); v_id uuid;
BEGIN
  IF p_role IS NOT NULL AND p_role NOT IN ('leader', 'staff') THEN
    RAISE EXCEPTION 'Vai trò nhận chỉ là leader hoặc staff' USING ERRCODE = '22023';
  END IF;
  INSERT INTO core_notifications (tenant_code, module, category, recipient_staff_id, recipient_role, title, body,
                                  ref_id, created_by)
  VALUES (v_code, coalesce(p_module, 'core'), coalesce(p_category, 'chung'), nullif(p_staff, ''), p_role,
          btrim(p_title), coalesce(p_body, ''), nullif(p_ref, ''), public.current_staff_name())
  RETURNING id INTO v_id;
  PERFORM pg_notify('core_notifications', v_code);
  RETURN json_build_object('id', v_id);
END $$;

CREATE OR REPLACE FUNCTION api.notification_read(p_id uuid DEFAULT NULL) RETURNS json
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE v_count int;
BEGIN
  PERFORM public.require_staff();
  INSERT INTO core_notification_reads (notification_id, staff_id)
  SELECT n.id, public.current_staff_id() FROM core_notifications n WHERE p_id IS NULL OR n.id = p_id
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN json_build_object('ok', true, 'marked', v_count);
END $$;

COMMENT ON VIEW api.notifications IS 'Thông báo của lõi cho người đang đăng nhập (đúng đơn vị, vai trò, người nhận).';
COMMENT ON FUNCTION api.notification_send(text, text, text, text, text, text, text) IS
  'Gửi thông báo trong ứng dụng cho đơn vị của người gọi: cả đơn vị, một vai trò (leader, staff) hoặc một người.';
COMMENT ON FUNCTION api.notification_read(uuid) IS 'Đánh dấu một thông báo (hoặc mọi thông báo, p_id rỗng) đã đọc.';

REVOKE ALL ON FUNCTION api.notification_send(text, text, text, text, text, text, text),
  api.notification_read(uuid) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT SELECT ON core_notifications TO "commune-app";
    GRANT SELECT, INSERT ON core_notification_reads TO "commune-app";
    GRANT SELECT ON api.notifications TO "commune-app";
    GRANT EXECUTE ON FUNCTION api.notification_send(text, text, text, text, text, text, text),
      api.notification_read(uuid) TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
