-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Tác tử AI có người duyệt (không gian Trí tuệ số [I]), dùng chung cho mọi gói nghiệp vụ.
-- Lõi có sẵn tác tử "core/theo-doi-tien-do" (mục 7): theo dõi mọi loại đối tượng có quy trình mà các gói khai báo
-- (mục "workflows"), gói mới không phải viết gì. Gói muốn thêm tác tử nghiệp vụ riêng thì khai báo ở mục "agents"
-- của module.json (migrate.sh ghi vào core_agents):
--   { "name": "goi-y-phan-cong", "title": "...", "description": "...",
--     "detect": "ham_phat_hien", "action": "ham_hanh_dong", "approver": "leader" | "staff", "everyMinutes": 60 }
--   * api.<detect>(p_tenant text) RETURNS json: đọc dữ liệu của gói [D], trả [{ "ref", "title", "reason", "params" }]
--     cho đơn vị p_tenant (tác tử chạy bằng quyền hệ thống nên hàm phải tự lọc theo p_tenant).
--   * api.<action>(<tham số>) RETURNS json: API sẵn có của gói, tự kiểm tra quyền người gọi; params của đề xuất
--     được truyền thành tham số có tên.
-- Dịch vụ điều phối chạy api.system_run_agents() định kỳ: mỗi tác tử tới hạn được chạy cho mọi đơn vị đang dùng
-- gói, kết quả thành đề xuất chờ duyệt. Tác tử không tự làm gì: cán bộ (lãnh đạo nếu approver = leader) duyệt thì lõi
-- gọi hàm hành động bằng chính quyền của cán bộ đó (con người trong vòng lặp), mọi quyết định ghi vào sổ ghi nhận.
-- Mô hình AI cục bộ viết thêm một câu giải thích cho mỗi đề xuất (ai_note); AI chưa sẵn sàng thì vẫn có lý do do
-- gói tính. Quản trị hệ thống xem, bật, tắt tác tử (api.agent_overview, api.agent_set_enabled).
-- Chạy lại nhiều lần không lỗi.

-- ===== 1. Sổ đăng ký tác tử (đồng bộ từ module.json mỗi lần db-setup) =====
CREATE TABLE IF NOT EXISTS core_agents (
  module        text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  name          text NOT NULL CHECK (name ~ '^[a-z][a-z0-9-]{0,62}$'),
  title         text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 120),
  description   text NOT NULL DEFAULT '' CHECK (length(description) <= 500),
  detect_rpc    text NOT NULL CHECK (detect_rpc ~ '^[a-z_][a-z0-9_]{0,62}$'),
  action_rpc    text NOT NULL CHECK (action_rpc ~ '^[a-z_][a-z0-9_]{0,62}$'),
  approver      text NOT NULL DEFAULT 'leader' CHECK (approver IN ('leader', 'staff')),
  every_minutes int  NOT NULL DEFAULT 60 CHECK (every_minutes BETWEEN 5 AND 10080),
  position      int  NOT NULL DEFAULT 0,
  enabled       boolean NOT NULL DEFAULT true,
  last_run_at   timestamptz,
  last_created  int NOT NULL DEFAULT 0,
  last_error    text,
  runs          bigint NOT NULL DEFAULT 0,
  failures      bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (module, name)
);
REVOKE ALL ON core_agents FROM PUBLIC;

-- Giữ trạng thái bật/tắt và thống kê khi gói được nạp lại; tác tử gói không còn khai báo thì bị xóa.
CREATE OR REPLACE FUNCTION public.agents_sync(p_module text, p_items json) RETURNS void
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  DELETE FROM core_agents WHERE module = p_module
     AND name NOT IN (SELECT a ->> 'name' FROM json_array_elements(coalesce(p_items, '[]'::json)) AS a);
  INSERT INTO core_agents (module, name, title, description, detect_rpc, action_rpc, approver, every_minutes, position)
  SELECT p_module, a.value ->> 'name', a.value ->> 'title', coalesce(a.value ->> 'description', ''),
         a.value ->> 'detect', a.value ->> 'action', coalesce(a.value ->> 'approver', 'leader'),
         coalesce((a.value ->> 'everyMinutes')::int, 60), a.ordinality::int
  FROM json_array_elements(coalesce(p_items, '[]'::json)) WITH ORDINALITY AS a
  ON CONFLICT (module, name) DO UPDATE SET title = EXCLUDED.title, description = EXCLUDED.description,
    detect_rpc = EXCLUDED.detect_rpc, action_rpc = EXCLUDED.action_rpc, approver = EXCLUDED.approver,
    every_minutes = EXCLUDED.every_minutes, position = EXCLUDED.position;
END $$;
REVOKE ALL ON FUNCTION public.agents_sync(text, json) FROM PUBLIC;

-- ===== 2. Đề xuất của tác tử =====
CREATE TABLE IF NOT EXISTS core_agent_proposals (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_code     text NOT NULL,
  module          text NOT NULL,
  agent           text NOT NULL,
  ref_id          text NOT NULL CHECK (length(ref_id) BETWEEN 1 AND 200),
  title           text NOT NULL CHECK (length(title) BETWEEN 1 AND 200),
  reason          text NOT NULL DEFAULT '' CHECK (length(reason) <= 1000),
  ai_note         text CHECK (length(ai_note) <= 500),
  params          jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(params) = 'object'),
  status          text NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'approved', 'rejected', 'failed', 'expired')),
  created_at      timestamptz NOT NULL DEFAULT now(),
  decided_at      timestamptz,
  decided_by      text,
  decided_by_name text,
  decision_note   text CHECK (length(decision_note) <= 500),
  result          jsonb,
  error           text
);
-- Mỗi đối tượng chỉ có một đề xuất đang chờ của cùng một tác tử.
CREATE UNIQUE INDEX IF NOT EXISTS core_agent_proposals_pending_idx
  ON core_agent_proposals (tenant_code, module, agent, ref_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS core_agent_proposals_tenant_idx ON core_agent_proposals (tenant_code, status, created_at DESC);

ALTER TABLE core_agent_proposals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON core_agent_proposals FROM PUBLIC;
DROP POLICY IF EXISTS core_agent_proposals_tenant ON core_agent_proposals;
CREATE POLICY core_agent_proposals_tenant ON core_agent_proposals TO "commune-app"
  USING (tenant_code = public.current_tenant_code()) WITH CHECK (tenant_code = public.current_tenant_code());

CREATE OR REPLACE VIEW api.agent_proposals WITH (security_invoker = true) AS
SELECT p.id, p.tenant_code, p.module, p.agent, g.title AS agent_title, g.approver, p.ref_id, p.title, p.reason,
       p.ai_note, p.params, p.status, p.created_at, p.decided_at, p.decided_by_name, p.decision_note, p.error
FROM core_agent_proposals p
LEFT JOIN core_agents g ON g.module = p.module AND g.name = p.agent;

-- ===== 3. Chạy tác tử (dịch vụ điều phối gọi, kèm X-Workflow-Token) =====
-- p_force: chạy mọi tác tử đang bật, bỏ qua lịch (kiểm thử, nút "Chạy ngay" của quản trị qua api.agent_run_now).
CREATE OR REPLACE FUNCTION public.agents_run(p_force boolean) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  a record; t record; v_items json; v_new int; v_count int;
  v_agents int := 0; v_created int := 0;
BEGIN
  UPDATE core_agent_proposals SET status = 'expired', decided_at = now()
   WHERE status = 'pending' AND created_at < now() - interval '7 days';
  FOR a IN SELECT g.* FROM core_agents g
            WHERE g.enabled AND (g.module = 'core' OR EXISTS (SELECT 1 FROM core_modules m WHERE m.name = g.module))
              AND (p_force OR g.last_run_at IS NULL
                                 OR g.last_run_at + make_interval(mins => g.every_minutes) <= now())
            ORDER BY g.module, g.position LOOP
    v_new := 0;
    BEGIN
      FOR t IN SELECT tn.code FROM tenants tn
                WHERE tn.status = 'active'
                  AND (a.module = 'core' OR EXISTS (SELECT 1 FROM tenant_modules tm
                                                     WHERE tm.tenant_id = tn.id AND tm.module = a.module))
                ORDER BY tn.code LOOP
        EXECUTE format('SELECT api.%I($1)', a.detect_rpc) INTO v_items USING t.code;
        -- Không đề xuất lại việc vừa được quyết định trong 7 ngày (đã duyệt, bị từ chối, lỗi).
        WITH c AS (SELECT x FROM json_array_elements(CASE WHEN json_typeof(v_items) = 'array' THEN v_items
                                                         ELSE '[]'::json END) AS x LIMIT 50),
        ins AS (
          INSERT INTO core_agent_proposals (tenant_code, module, agent, ref_id, title, reason, params)
          SELECT t.code, a.module, a.name, left(x ->> 'ref', 200), left(x ->> 'title', 200),
                 left(coalesce(x ->> 'reason', ''), 1000),
                 CASE WHEN json_typeof(x -> 'params') = 'object' THEN (x -> 'params')::jsonb ELSE '{}'::jsonb END
          FROM c
          WHERE coalesce(x ->> 'ref', '') <> '' AND coalesce(x ->> 'title', '') <> ''
            AND NOT EXISTS (SELECT 1 FROM core_agent_proposals p
                             WHERE p.tenant_code = t.code AND p.module = a.module AND p.agent = a.name
                               AND p.ref_id = x ->> 'ref'
                               AND (p.status = 'pending' OR p.decided_at > now() - interval '7 days'))
          ON CONFLICT DO NOTHING
          RETURNING 1)
        SELECT count(*) INTO v_count FROM ins;
        v_new := v_new + v_count;
      END LOOP;
      UPDATE core_agents SET last_run_at = now(), runs = runs + 1, last_created = v_new, last_error = NULL
       WHERE module = a.module AND name = a.name;
    EXCEPTION WHEN OTHERS THEN
      UPDATE core_agents SET last_run_at = now(), runs = runs + 1, failures = failures + 1, last_created = 0,
             last_error = left(SQLERRM, 300)
       WHERE module = a.module AND name = a.name;
    END;
    v_agents := v_agents + 1;
    v_created := v_created + v_new;
  END LOOP;
  RETURN json_build_object('agents', v_agents, 'created', v_created);
END $$;
REVOKE ALL ON FUNCTION public.agents_run(boolean) FROM PUBLIC;

CREATE OR REPLACE FUNCTION api.system_run_agents(p_force boolean DEFAULT false) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  RETURN public.agents_run(p_force);
END $$;

-- Đề xuất mới chưa có lời giải thích của AI (dịch vụ điều phối gửi sang AI cục bộ rồi lưu lại).
CREATE OR REPLACE FUNCTION api.system_agent_notes_pending() RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  RETURN (SELECT coalesce(json_agg(json_build_object('id', p.id, 'agent', g.title, 'title', p.title, 'reason', p.reason)
                                   ORDER BY p.created_at), '[]'::json)
          FROM (SELECT * FROM core_agent_proposals
                 WHERE status = 'pending' AND ai_note IS NULL AND created_at > now() - interval '1 day'
                 ORDER BY created_at LIMIT 10) p
          JOIN core_agents g ON g.module = p.module AND g.name = p.agent);
END $$;

CREATE OR REPLACE FUNCTION api.system_agent_note_store(p_id uuid, p_note text) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  UPDATE core_agent_proposals SET ai_note = left(btrim(p_note), 500)
   WHERE id = p_id AND status = 'pending' AND ai_note IS NULL AND length(btrim(coalesce(p_note, ''))) > 0;
  RETURN json_build_object('stored', FOUND);
END $$;

-- ===== 4. Cán bộ duyệt hoặc từ chối =====
-- Ghi quyết định vào sổ ghi nhận của đơn vị (hàm của lõi, chỉ ghi cho đề xuất chính người gọi vừa quyết định).
CREATE OR REPLACE FUNCTION public.agent_ledger(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE p core_agent_proposals;
BEGIN
  SELECT * INTO p FROM core_agent_proposals
   WHERE id = p_id AND tenant_code = public.current_tenant_code() AND decided_by = public.current_staff_id()
     AND status IN ('approved', 'rejected', 'failed');
  IF NOT FOUND THEN RETURN; END IF;
  PERFORM public.ledger_record((SELECT id FROM tenants WHERE code = p.tenant_code), p.ref_id,
    'agent_' || p.status, coalesce(p.decided_by_name, ''),
    p.module || '/' || p.agent || ': ' || p.title || coalesce(' — ' || p.decision_note, ''), p.decided_at);
END $$;
REVOKE ALL ON FUNCTION public.agent_ledger(uuid) FROM PUBLIC;

-- Chạy bằng quyền người gọi (SECURITY INVOKER): hàm hành động của gói thấy đúng token, vai trò, đơn vị của cán bộ.
CREATE OR REPLACE FUNCTION api.agent_decide(p_id uuid, p_approve boolean, p_note text DEFAULT NULL) RETURNS json
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
  v_code   text := public.require_staff();
  p        core_agent_proposals;
  a        core_agents;
  v_args   text;
  v_result json;
  v_status text;
  v_error  text;
BEGIN
  SELECT * INTO p FROM core_agent_proposals WHERE id = p_id AND tenant_code = v_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không có đề xuất này' USING ERRCODE = 'PT404'; END IF;
  IF p.status <> 'pending' THEN RAISE EXCEPTION 'Đề xuất đã được xử lý' USING ERRCODE = 'PT409'; END IF;
  SELECT * INTO a FROM core_agents WHERE module = p.module AND name = p.agent;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tác tử không còn được cài' USING ERRCODE = 'PT409'; END IF;
  IF a.approver = 'leader' AND NOT public.has_role('leader') THEN
    RAISE EXCEPTION 'Chỉ lãnh đạo đơn vị được duyệt đề xuất của tác tử này' USING ERRCODE = '42501';
  END IF;
  IF length(coalesce(p_note, '')) > 500 THEN RAISE EXCEPTION 'Ghi chú tối đa 500 ký tự' USING ERRCODE = '22023'; END IF;

  IF NOT coalesce(p_approve, false) THEN
    v_status := 'rejected';
  ELSE
    SELECT string_agg(format('%I => %L', k, v), ', ' ORDER BY k) INTO v_args
      FROM jsonb_each_text(p.params) AS e(k, v) WHERE k ~ '^[a-z_][a-z0-9_]{0,62}$';
    BEGIN
      EXECUTE format('SELECT to_json(api.%I(%s))', a.action_rpc, coalesce(v_args, '')) INTO v_result;
      v_status := 'approved';
    EXCEPTION WHEN OTHERS THEN
      v_status := 'failed';
      v_error := left(SQLERRM, 300);
    END;
  END IF;

  UPDATE core_agent_proposals SET status = v_status, decided_at = now(), decided_by = public.current_staff_id(),
         decided_by_name = public.current_staff_name(), decision_note = nullif(btrim(coalesce(p_note, '')), ''),
         result = v_result::jsonb, error = v_error
   WHERE id = p.id;
  PERFORM public.agent_ledger(p.id);
  RETURN json_build_object('id', p.id, 'status', v_status, 'result', v_result, 'error', v_error);
END $$;

-- ===== 5. Quản trị và giám sát tác tử =====
-- Quản trị hệ thống: mọi tác tử, số đề xuất theo trạng thái trên toàn hệ thống. Cán bộ: tác tử của các gói đơn vị
-- đang dùng, số đề xuất của đơn vị mình.
CREATE OR REPLACE FUNCTION api.agent_overview() RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_admin boolean := public.is_sys_admin(); v_code text;
BEGIN
  IF NOT v_admin THEN v_code := public.require_staff(); END IF;
  RETURN (
    SELECT coalesce(json_agg(json_build_object(
      'module', g.module, 'name', g.name, 'title', g.title, 'description', g.description, 'approver', g.approver,
      'everyMinutes', g.every_minutes, 'enabled', g.enabled, 'lastRunAt', g.last_run_at,
      'lastCreated', g.last_created, 'lastError', g.last_error, 'runs', g.runs, 'failures', g.failures,
      'pending', coalesce(s.pending, 0), 'approved', coalesce(s.approved, 0), 'rejected', coalesce(s.rejected, 0),
      'failed', coalesce(s.failed, 0), 'expired', coalesce(s.expired, 0))
      ORDER BY g.module, g.position), '[]'::json)
    FROM core_agents g
    LEFT JOIN LATERAL (
      SELECT count(*) FILTER (WHERE p.status = 'pending')  AS pending,
             count(*) FILTER (WHERE p.status = 'approved') AS approved,
             count(*) FILTER (WHERE p.status = 'rejected') AS rejected,
             count(*) FILTER (WHERE p.status = 'failed')   AS failed,
             count(*) FILTER (WHERE p.status = 'expired')  AS expired
      FROM core_agent_proposals p
      WHERE p.module = g.module AND p.agent = g.name AND (v_admin OR p.tenant_code = v_code)) s ON true
    WHERE (g.module = 'core' OR EXISTS (SELECT 1 FROM core_modules m WHERE m.name = g.module))
      AND (v_admin OR g.module = 'core' OR EXISTS (SELECT 1 FROM tenant_modules tm JOIN tenants t ON t.id = tm.tenant_id
                                                    WHERE t.code = v_code AND tm.module = g.module)));
END $$;

CREATE OR REPLACE FUNCTION api.agent_set_enabled(p_module text, p_name text, p_enabled boolean) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_sys_admin() THEN
    RAISE EXCEPTION 'Chỉ quản trị hệ thống được bật, tắt tác tử' USING ERRCODE = '42501';
  END IF;
  UPDATE core_agents SET enabled = coalesce(p_enabled, false) WHERE module = p_module AND name = p_name;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không có tác tử này' USING ERRCODE = 'PT404'; END IF;
  RETURN json_build_object('module', p_module, 'name', p_name, 'enabled', coalesce(p_enabled, false));
END $$;

CREATE OR REPLACE FUNCTION api.agent_run_now() RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_sys_admin() THEN
    RAISE EXCEPTION 'Chỉ quản trị hệ thống được chạy tác tử ngay' USING ERRCODE = '42501';
  END IF;
  RETURN public.agents_run(true);
END $$;

-- ===== 7. Tác tử có sẵn của lõi =====
-- "Theo dõi tiến độ": với mọi loại đối tượng có quy trình của các gói đơn vị đang dùng (core_workflows: bảng ảo có
-- id, status, tenant_code), đối tượng chưa kết thúc mà không có bước xử lý nào trong 3 ngày (theo sổ ghi nhận) thì
-- đề xuất nhắc cán bộ của đơn vị. Hành động: api.notification_send (13-thong-bao.sql), lãnh đạo duyệt.
CREATE OR REPLACE FUNCTION api.core_agent_stale(p_tenant text) RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_tenant uuid;
  w        record;
  v_part   json;
  v_out    jsonb := '[]'::jsonb;
BEGIN
  SELECT id INTO v_tenant FROM tenants WHERE code = p_tenant AND status = 'active';
  IF v_tenant IS NULL THEN RETURN '[]'::json; END IF;
  FOR w IN SELECT cw.* FROM core_workflows cw
            JOIN tenant_modules tm ON tm.module = cw.module AND tm.tenant_id = v_tenant
            JOIN core_modules m ON m.name = cw.module
            ORDER BY cw.module, cw.name LOOP
    EXECUTE format($q$
      SELECT coalesce(json_agg(json_build_object(
        'ref', x.id,
        'title', 'Nhắc xử lý ' || lower(%1$L) || ' ' || x.id,
        'reason', %1$L || ' ' || x.id || ' đang ở trạng thái "' || x.status || '", '
                  || CASE WHEN x.last IS NULL THEN 'chưa có bước xử lý nào được ghi sổ'
                          ELSE 'không có bước xử lý nào ' || floor(extract(epoch FROM now() - x.last) / 86400)::int
                               || ' ngày (bước gần nhất ' || to_char(x.last AT TIME ZONE public.ops_timezone(), 'DD/MM/YYYY') || ')' END
                  || '.',
        'params', json_build_object(
          'p_title', 'Nhắc xử lý ' || lower(%1$L) || ' ' || x.id,
          'p_body', %1$L || ' ' || x.id || ' chưa có bước xử lý mới. Nhắc từ tác tử AI theo dõi tiến độ.',
          'p_ref', x.id, 'p_role', 'staff', 'p_module', %2$L, 'p_category', 'nhac-viec'))
        ORDER BY x.last NULLS FIRST, x.id), '[]'::json)
      FROM (
        SELECT v.id::text AS id, v.status::text AS status,
               (SELECT max(l.created_at) FROM ledger_entries l WHERE l.tenant_id = $3 AND l.ref_id = v.id::text) AS last
        FROM api.%3$I v
        WHERE v.tenant_code = $1 AND NOT (v.status::text = ANY ($2))
      ) x
      WHERE coalesce(x.last, '-infinity'::timestamptz) < now() - interval '3 days'
      LIMIT 20
    $q$, w.label, w.module, w.view_name) INTO v_part USING p_tenant, w.final, v_tenant;
    v_out := v_out || coalesce(v_part, '[]'::json)::jsonb;
  END LOOP;
  RETURN v_out::json;
END $$;
REVOKE ALL ON FUNCTION api.core_agent_stale(text) FROM PUBLIC;

INSERT INTO core_agents (module, name, title, description, detect_rpc, action_rpc, approver, every_minutes, position)
VALUES ('core', 'theo-doi-tien-do', 'Theo dõi tiến độ',
        'Mọi loại đối tượng có quy trình của các gói (hồ sơ, đơn, phiếu...): chưa kết thúc mà 3 ngày không có bước xử '
        || 'lý nào thì đề xuất nhắc cán bộ của đơn vị. Có sẵn trong lõi, gói không phải khai báo.',
        'core_agent_stale', 'notification_send', 'leader', 360, 0)
ON CONFLICT (module, name) DO UPDATE SET title = EXCLUDED.title, description = EXCLUDED.description,
  detect_rpc = EXCLUDED.detect_rpc, action_rpc = EXCLUDED.action_rpc, approver = EXCLUDED.approver,
  every_minutes = EXCLUDED.every_minutes, position = EXCLUDED.position;

COMMENT ON FUNCTION api.core_agent_stale(text) IS
  'Tác tử AI của lõi: đối tượng có quy trình đứng yên 3 ngày (chỉ lõi gọi khi chạy tác tử).';
COMMENT ON VIEW api.agent_proposals IS
  'Tác tử AI: đề xuất của các tác tử cho đơn vị của người gọi (RLS). Duyệt hoặc từ chối bằng agent_decide.';
COMMENT ON FUNCTION api.agent_decide(uuid, boolean, text) IS
  'Tác tử AI: duyệt (gọi hàm hành động của gói bằng quyền người duyệt) hoặc từ chối một đề xuất; ghi sổ ghi nhận.';
COMMENT ON FUNCTION api.agent_overview() IS
  'Tác tử AI: danh sách tác tử, lịch chạy, lỗi gần nhất, số đề xuất theo trạng thái (quản trị: toàn hệ thống).';
COMMENT ON FUNCTION api.agent_set_enabled(text, text, boolean) IS 'Tác tử AI: bật, tắt một tác tử (quản trị hệ thống).';
COMMENT ON FUNCTION api.agent_run_now() IS 'Tác tử AI: chạy ngay mọi tác tử đang bật (quản trị hệ thống).';
COMMENT ON FUNCTION api.system_run_agents(boolean) IS 'Tác tử AI: chạy tác tử tới hạn (dịch vụ điều phối, cần X-Workflow-Token).';
COMMENT ON FUNCTION api.system_agent_notes_pending() IS 'Tác tử AI: đề xuất chờ lời giải thích của AI (cần X-Workflow-Token).';
COMMENT ON FUNCTION api.system_agent_note_store(uuid, text) IS 'Tác tử AI: lưu lời giải thích của AI (cần X-Workflow-Token).';

-- ===== 6. Quyền =====
REVOKE ALL ON FUNCTION api.system_run_agents(boolean), api.system_agent_notes_pending(),
  api.system_agent_note_store(uuid, text), api.agent_decide(uuid, boolean, text), api.agent_overview(),
  api.agent_set_enabled(text, text, boolean), api.agent_run_now() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.system_run_agents(boolean), api.system_agent_notes_pending(),
  api.system_agent_note_store(uuid, text) TO web_anon;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT SELECT ON core_agents TO "commune-app";
    GRANT SELECT ON core_agent_proposals TO "commune-app";
    GRANT UPDATE (status, decided_at, decided_by, decided_by_name, decision_note, result, error)
      ON core_agent_proposals TO "commune-app";
    GRANT SELECT ON api.agent_proposals TO "commune-app";
    GRANT EXECUTE ON FUNCTION public.agent_ledger(uuid), api.agent_decide(uuid, boolean, text), api.agent_overview(),
      api.agent_set_enabled(text, text, boolean), api.agent_run_now() TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
