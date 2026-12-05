-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Hàng đợi giao dịch, dùng chung cho các gói. Không mở API ghi sự kiện cho khách hay người dùng.
CREATE TABLE IF NOT EXISTS core_event_subscriptions (
  module text NOT NULL,
  topic text NOT NULL CHECK (topic ~ '^[a-z][a-z0-9_.-]{1,100}$'),
  handler text NOT NULL CHECK (handler ~ '^[a-z_][a-z0-9_]{0,62}$'),
  PRIMARY KEY (module, topic, handler)
);
CREATE TABLE IF NOT EXISTS core_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source text NOT NULL,
  tenant_id uuid NOT NULL REFERENCES tenants(id),
  topic text NOT NULL CHECK (topic ~ '^[a-z][a-z0-9_.-]{1,100}$'),
  event_key text NOT NULL CHECK (length(event_key) BETWEEN 1 AND 200),
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object' AND octet_length(payload::text) <= 8192),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (source, tenant_id, topic, event_key)
);
CREATE TABLE IF NOT EXISTS core_event_deliveries (
  event_id uuid NOT NULL REFERENCES core_events(id) ON DELETE CASCADE,
  module text NOT NULL,
  handler text NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'done', 'dead', 'cancelled')),
  attempts int NOT NULL DEFAULT 0,
  next_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  last_error_code text,
  PRIMARY KEY (event_id, module, handler)
);
CREATE INDEX IF NOT EXISTS core_event_pending_idx ON core_event_deliveries(next_at) WHERE status = 'pending';
ALTER TABLE core_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE core_event_deliveries ENABLE ROW LEVEL SECURITY;
ALTER TABLE core_event_subscriptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON core_events, core_event_deliveries, core_event_subscriptions FROM PUBLIC, web_anon, "commune-app";

-- Chỉ chủ migration đăng ký handler public.<fn>(uuid, uuid, jsonb); không nhận mã SQL từ API.
CREATE OR REPLACE FUNCTION public.event_subscriptions_sync(p_module text, p_rows json) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE s json;
BEGIN
  DELETE FROM core_event_subscriptions WHERE module = p_module;
  FOR s IN SELECT value FROM json_array_elements(coalesce(p_rows, '[]'::json)) LOOP
    IF (s->>'handler') IS NULL OR (s->>'handler') !~ '^[a-z_][a-z0-9_]{0,62}$'
       OR to_regprocedure(format('public.%I(uuid,uuid,jsonb)', s->>'handler')) IS NULL THEN
      RAISE EXCEPTION 'Invalid event handler';
    END IF;
    INSERT INTO core_event_subscriptions(module, topic, handler) VALUES(p_module, s->>'topic', s->>'handler');
  END LOOP;
END $$;

-- Gọi từ trigger/hàm nghiệp vụ đã kiểm tra quyền: cùng transaction với dữ liệu nguồn.
-- Sự kiện không phát lại khi retry cùng key. Chỉ gói đang bật tại đơn vị mới nhận sự kiện.
CREATE OR REPLACE FUNCTION public.event_publish(p_source text, p_tenant uuid, p_topic text, p_key text, p_payload jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_id uuid;
BEGIN
  IF NOT public.tenant_has_module(p_tenant, p_source) OR NOT EXISTS (SELECT 1 FROM tenants WHERE id=p_tenant AND status='active') THEN
    RETURN NULL;
  END IF;
  INSERT INTO core_events(source, tenant_id, topic, event_key, payload)
  VALUES(p_source, p_tenant, p_topic, p_key, p_payload)
  ON CONFLICT (source, tenant_id, topic, event_key) DO NOTHING RETURNING id INTO v_id;
  IF v_id IS NULL THEN
    SELECT id INTO v_id FROM core_events WHERE source=p_source AND tenant_id=p_tenant AND topic=p_topic AND event_key=p_key;
    RETURN v_id;
  END IF;
  INSERT INTO core_event_deliveries(event_id, module, handler)
  SELECT v_id, s.module, s.handler FROM core_event_subscriptions s
  WHERE s.topic=p_topic AND public.tenant_has_module(p_tenant, s.module);
  RETURN v_id;
END $$;

-- Mỗi handler phải chỉ có side effects SQL trong cùng transaction, không gửi HTTP trực tiếp.
-- FOR UPDATE SKIP LOCKED cho phép nhiều worker. Lỗi handler rollback phần việc của handler, sau đó retry.
CREATE OR REPLACE FUNCTION api.system_dispatch_events(p_limit int DEFAULT 20) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE r record; v_done int := 0; v_failed int := 0; v_cancelled int := 0; v_code text;
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Internal service required' USING ERRCODE='42501'; END IF;
  FOR r IN SELECT d.event_id, d.module, d.handler, d.attempts, e.tenant_id, e.source, e.topic, e.payload
    FROM core_event_deliveries d JOIN core_events e ON e.id=d.event_id
    WHERE d.status='pending' AND d.next_at<=now() ORDER BY d.next_at, d.event_id
    LIMIT least(greatest(coalesce(p_limit,20),1),50) FOR UPDATE OF d SKIP LOCKED
  LOOP
    IF NOT public.tenant_has_module(r.tenant_id,r.source) OR NOT public.tenant_has_module(r.tenant_id,r.module)
       OR NOT EXISTS (SELECT 1 FROM tenants WHERE id=r.tenant_id AND status='active')
       OR NOT EXISTS (SELECT 1 FROM core_event_subscriptions s WHERE s.module=r.module AND s.topic=r.topic AND s.handler=r.handler) THEN
      UPDATE core_event_deliveries SET status='cancelled', finished_at=now()
      WHERE event_id=r.event_id AND module=r.module AND handler=r.handler;
      v_cancelled := v_cancelled+1;
      CONTINUE;
    END IF;
    BEGIN
      EXECUTE format('SELECT public.%I($1,$2,$3)',r.handler) USING r.event_id,r.tenant_id,r.payload;
      UPDATE core_event_deliveries SET status='done', finished_at=now(), attempts=attempts+1, last_error_code=NULL
      WHERE event_id=r.event_id AND module=r.module AND handler=r.handler;
      v_done := v_done+1;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_code = RETURNED_SQLSTATE;
      UPDATE core_event_deliveries SET attempts=attempts+1, last_error_code=v_code,
        status=CASE WHEN attempts+1>=5 THEN 'dead' ELSE 'pending' END,
        next_at=now()+make_interval(secs => (15 * power(2, least(attempts, 4)))::int),
        finished_at=CASE WHEN attempts+1>=5 THEN now() ELSE NULL END
      WHERE event_id=r.event_id AND module=r.module AND handler=r.handler;
      v_failed := v_failed+1;
    END;
  END LOOP;
  RETURN json_build_object('done',v_done,'failed',v_failed,'cancelled',v_cancelled);
END $$;

-- Chỉ số tổng hợp không chứa payload/secret. Quản trị hệ thống xem toàn hệ thống.
CREATE OR REPLACE FUNCTION api.event_bus_overview() RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_result json;
BEGIN
  IF NOT public.is_sys_admin() THEN RAISE EXCEPTION 'Administrator required' USING ERRCODE='42501'; END IF;
  SELECT json_build_object('events',(SELECT count(*) FROM core_events),
    'pending',count(*) FILTER(WHERE status='pending'),'done',count(*) FILTER(WHERE status='done'),
    'dead',count(*) FILTER(WHERE status='dead'),'cancelled',count(*) FILTER(WHERE status='cancelled'))
  INTO v_result FROM core_event_deliveries;
  RETURN v_result;
END $$;
REVOKE ALL ON FUNCTION public.event_subscriptions_sync(text,json), public.event_publish(text,uuid,text,text,jsonb),
  api.system_dispatch_events(int), api.event_bus_overview() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.system_dispatch_events(int) TO web_anon;
GRANT EXECUTE ON FUNCTION api.event_bus_overview() TO "commune-app";
NOTIFY pgrst, 'reload schema';
