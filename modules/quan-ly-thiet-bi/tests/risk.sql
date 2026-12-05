-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Run only in isolated demo DB with quan-ly-thiet-bi installed.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); ca text:='risk-test-'||a; cb text:='risk-test-'||b; r jsonb;
BEGIN
  IF has_function_privilege('web_anon','api.iot_risk_priority(text)','EXECUTE') OR
     has_function_privilege('commune-app','api.iot_agent_risk(text)','EXECUTE') THEN RAISE EXCEPTION 'Risk permissions'; END IF;
  INSERT INTO public.tenants(id,code,name) VALUES(a,ca,'Risk A'),(b,cb,'Risk B');
  INSERT INTO public.tenant_modules(tenant_id,module) VALUES(a,'quan-ly-thiet-bi'),(b,'quan-ly-thiet-bi');
  INSERT INTO quan_ly_thiet_bi.device_config(tenant_id,device_id,kind,label,normal_value,threshold)
    VALUES(a,'HOT-1','temperature','Hot',20,35),(a,'UNKNOWN-1','temperature','Unknown',20,35),(b,'OTHER-1','temperature','Other',20,35);
  INSERT INTO quan_ly_thiet_bi.devices(tenant_id,device_id,kind,value,measured_at,event_id,last_seen)
    VALUES(a,'HOT-1','temperature',45,now(),gen_random_uuid(),now()),(b,'OTHER-1','temperature',45,now(),gen_random_uuid(),now());
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub','test','tenant_id',ca,'realm_access',jsonb_build_object('roles',jsonb_build_array('leader')))::text,true);
  r:=api.iot_risk_priority(NULL);
  IF jsonb_array_length(r->'devices')<>2 OR r->'devices'->0->>'device_id'<>'HOT-1' OR (r->'devices'->0->>'score')::int<55 THEN RAISE EXCEPTION 'Wrong risk ranking %',r; END IF;
  IF jsonb_array_length(api.iot_agent_risk(ca))<>1 THEN RAISE EXCEPTION 'Risk proposal missing'; END IF;
  BEGIN
    PERFORM api.iot_risk_priority(cb);
    RAISE EXCEPTION 'Cross-organization risk access';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  UPDATE quan_ly_thiet_bi.devices SET value=20 WHERE tenant_id=a AND device_id='HOT-1';
  BEGIN
    PERFORM api.iot_agent_risk_notify('IOT:HOT-1');
    RAISE EXCEPTION 'Stale risk proposal accepted';
  EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;
  END;
  DELETE FROM public.tenant_modules WHERE tenant_id=a AND module='quan-ly-thiet-bi';
  IF jsonb_array_length(api.iot_agent_risk(ca))<>0 THEN RAISE EXCEPTION 'Disabled module proposal'; END IF;
  RAISE NOTICE 'Risk ranking, module scope, proposal and stale-action checks passed';
END $$;
ROLLBACK;
