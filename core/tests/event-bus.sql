-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Chỉ chạy trên bản demo độc lập. Không giữ thay đổi sau test.
BEGIN;
UPDATE core_event_deliveries SET next_at=now()+interval '1 day' WHERE status='pending';
CREATE TABLE public.event_test_receipts (event_id uuid PRIMARY KEY, tenant_id uuid NOT NULL);
CREATE FUNCTION public.event_test_handler(uuid,uuid,jsonb) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF $3->>'fail'='true' THEN RAISE EXCEPTION 'test failure'; END IF;
  INSERT INTO public.event_test_receipts VALUES ($1,$2);
END $$;
DO $$
DECLARE t uuid:=gen_random_uuid(); other_t uuid:=gen_random_uuid(); first_id uuid; failed_id uuid; cancelled_id uuid;
BEGIN
  INSERT INTO tenants(id,code,name) VALUES(t,'event-test-'||t,'Test'),(other_t,'event-test-'||other_t,'Test');
  INSERT INTO core_modules(name,title,version) VALUES('event-test-source','Test source','1.0.0'),('event-test-consumer','Test consumer','1.0.0');
  INSERT INTO tenant_modules(tenant_id,module) VALUES(t,'event-test-source'),(t,'event-test-consumer');
  PERFORM public.event_subscriptions_sync('event-test-consumer','[{"topic":"test.opened","handler":"event_test_handler"}]'::json);
  IF public.event_publish('event-test-source',other_t,'test.opened','1','{}') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected cross-tenant publish'; END IF;
  first_id:=public.event_publish('event-test-source',t,'test.opened','1','{}');
  IF first_id IS NULL OR first_id IS DISTINCT FROM public.event_publish('event-test-source',t,'test.opened','1','{}') THEN RAISE EXCEPTION 'Dedup failure'; END IF;
  INSERT INTO core_settings(key,value) VALUES('workflow_token_sha256',encode(sha256(convert_to('test-only','UTF8')),'hex')) ON CONFLICT(key) DO UPDATE SET value=EXCLUDED.value;
  PERFORM set_config('request.headers','{}',true);
  BEGIN
    PERFORM api.system_dispatch_events(20);
    RAISE EXCEPTION 'Unauthorized dispatch';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.headers','{"x-workflow-token":"test-only"}',true);
  PERFORM api.system_dispatch_events(20);
  PERFORM api.system_dispatch_events(20);
  IF (SELECT count(*) FROM event_test_receipts WHERE event_id=first_id AND tenant_id=t)<>1 THEN RAISE EXCEPTION 'Exactly-once SQL effect failed'; END IF;
  failed_id:=public.event_publish('event-test-source',t,'test.opened','2','{"fail":true}');
  FOR i IN 1..5 LOOP
    UPDATE core_event_deliveries SET next_at=now() WHERE event_id=failed_id;
    PERFORM api.system_dispatch_events(20);
  END LOOP;
  IF NOT EXISTS(SELECT 1 FROM core_event_deliveries WHERE event_id=failed_id AND status='dead' AND attempts=5) THEN RAISE EXCEPTION 'Retry limit failed'; END IF;
  cancelled_id:=public.event_publish('event-test-source',t,'test.opened','3','{}');
  DELETE FROM tenant_modules WHERE tenant_id=t AND module='event-test-consumer';
  PERFORM api.system_dispatch_events(20);
  IF NOT EXISTS(SELECT 1 FROM core_event_deliveries WHERE event_id=cancelled_id AND status='cancelled') THEN RAISE EXCEPTION 'Disabled module should cancel'; END IF;
  RAISE NOTICE 'Event bus checks passed';
END $$;
ROLLBACK;
