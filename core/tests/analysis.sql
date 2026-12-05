-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Run only in an isolated demo database. All fixture changes roll back.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid();
  ca text:='analysis-test-'||a; cb text:='analysis-test-'||b;
  module_name text:='analysis-test-'||substr(a::text,1,8);
  start_at timestamptz:=date_trunc('day',now() AT TIME ZONE public.ops_timezone()) AT TIME ZONE public.ops_timezone();
  p jsonb; q jsonb;
BEGIN
  IF has_function_privilege('web_anon','api.analysis_process(integer,text)','EXECUTE') OR
     has_function_privilege('web_anon','api.analysis_agent_queue(text)','EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous analytics access';
  END IF;
  INSERT INTO public.tenants(id,code,name) VALUES(a,ca,'Analysis A'),(b,cb,'Analysis B');
  INSERT INTO public.core_modules(name,title,version) VALUES(module_name,'Analysis test','0.1.0');
  INSERT INTO public.tenant_modules(tenant_id,module) VALUES(a,module_name),(b,module_name);
  INSERT INTO public.core_workflows(name,module,label,view_name,final)
    VALUES(module_name,module_name,'Test','unused_test_view',ARRAY['approved']);
  PERFORM public.ledger_record(a,'TEST-SAME','submitted','test','',start_at-interval '2 days');
  PERFORM public.ledger_record(a,'TEST-SAME','approved','test','',start_at-interval '2 days'+interval '2 hours');
  PERFORM public.ledger_record(b,'TEST-SAME','submitted','test','',start_at-interval '2 days');
  PERFORM public.ledger_record(b,'TEST-SAME','approved','test','',start_at-interval '2 days'+interval '5 hours');
  PERFORM public.ledger_record(a,'TEST-TODAY','submitted','test','',start_at+interval '1 second');
  INSERT INTO public.core_agents(module,name,title,detect_rpc,action_rpc)
    VALUES(module_name,'a','A','unused','unused'),(module_name,'b','B','unused','unused');
  INSERT INTO public.core_agent_proposals(tenant_code,module,agent,ref_id,title)
    VALUES(ca,module_name,'a','TEST-SAME','A'),(ca,module_name,'b','TEST-SAME','B'),
          (cb,module_name,'a','TEST-SAME','A');
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub','test','tenant_id',ca,'realm_access',jsonb_build_object('roles',jsonb_build_array('leader')))::text,true);
  p:=api.analysis_process(30,NULL);
  IF (p->>'events')::int<>2 OR (p->>'completed_samples')::int<>1 OR (p->>'mean_cycle_hours')::numeric<>2 OR jsonb_array_length(p->'daily')<>30 THEN
    RAISE EXCEPTION 'Unexpected process analytics %',p;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(p->'transitions') e WHERE e->>'source'='submitted' AND e->>'target'='approved' AND (e->>'count')::int=1) THEN
    RAISE EXCEPTION 'Observed transition missing';
  END IF;
  q:=api.analysis_agent_queue(NULL);
  IF (q->>'pending')::int<>2 OR (q->>'overlapping_objects')::int<>1 OR jsonb_array_length(q->'review_groups')<>1 THEN
    RAISE EXCEPTION 'Unexpected leader queue %',q;
  END IF;
  BEGIN
    PERFORM api.analysis_process(30,cb);
    RAISE EXCEPTION 'Cross-organization access succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claims','{"sub":"test","realm_access":{"roles":["sys_admin"]}}',true);
  p:=api.analysis_process(30,cb);
  IF (p->>'mean_cycle_hours')::numeric<>5 THEN RAISE EXCEPTION 'Wrong admin scope'; END IF;
  q:=api.analysis_agent_queue(ca);
  IF jsonb_array_length(q->'review_groups')<>0 OR (q->>'overlapping_objects')::int<>1 THEN RAISE EXCEPTION 'Admin exposed object IDs'; END IF;
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub','test','tenant_id',ca,'realm_access',jsonb_build_object('roles',jsonb_build_array('officer')))::text,true);
  BEGIN
    PERFORM api.analysis_agent_queue(NULL);
    RAISE EXCEPTION 'Officer analytics access succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RAISE NOTICE 'Analytics scope, closed days, transitions, overlaps and aggregate checks passed';
END $$;
ROLLBACK;
