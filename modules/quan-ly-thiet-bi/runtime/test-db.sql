-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Integration test (requires installed module). Everything rolled back.
BEGIN;
INSERT INTO public.tenants(id,code,name) VALUES ('99110000-0000-4000-8000-000000000001','iot-test-a','IoT test A'),('99110000-0000-4000-8000-000000000002','iot-test-b','IoT test B');
INSERT INTO public.tenant_modules(tenant_id,module) VALUES ('99110000-0000-4000-8000-000000000001','quan-ly-thiet-bi'),('99110000-0000-4000-8000-000000000002','quan-ly-thiet-bi');
SELECT quan_ly_thiet_bi.seed_devices('99110000-0000-4000-8000-000000000001');
SELECT quan_ly_thiet_bi.seed_devices('99110000-0000-4000-8000-000000000002');
DO $$
DECLARE r jsonb;
BEGIN
 r:=quan_ly_thiet_bi.ingest('iot-test-a','99110000-0000-4000-8000-000000000003','TEMP-001','temperature',40,now());
 IF r->>'incident' IS NULL THEN RAISE EXCEPTION 'No incident'; END IF;
 r:=quan_ly_thiet_bi.ingest('iot-test-a','99110000-0000-4000-8000-000000000003','TEMP-001','temperature',40,now());
 IF r->>'duplicate'<>'true' THEN RAISE EXCEPTION 'Duplicate accepted'; END IF;
 r:=quan_ly_thiet_bi.ingest('iot-test-a','99110000-0000-4000-8000-000000000004','TEMP-001','temperature',20,now()-interval '8 days');
 IF (SELECT value FROM quan_ly_thiet_bi.devices WHERE tenant_id='99110000-0000-4000-8000-000000000001' AND device_id='TEMP-001')<>40 THEN RAISE EXCEPTION 'Old event overwrote twin'; END IF;
 PERFORM quan_ly_thiet_bi.ingest('iot-test-b','99110000-0000-4000-8000-000000000005','HUM-001','humidity',50,now());
 IF (SELECT sum(samples) FROM quan_ly_thiet_bi.hourly_metrics WHERE tenant_id='99110000-0000-4000-8000-000000000001')<>2 THEN RAISE EXCEPTION 'Warm count mismatch'; END IF;
 BEGIN
   PERFORM quan_ly_thiet_bi.ingest('iot-test-a',gen_random_uuid(),'UNKNOWN','temperature',30,now());
   RAISE EXCEPTION 'Unregistered device accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END $$;
SET LOCAL ROLE "commune-app";
SELECT set_config('request.jwt.claims','{"sub":"iot-test-staff","tenant_id":"iot-test-a","realm_access":{"roles":["officer"]}}',true);
DO $$ BEGIN
 IF jsonb_array_length(api.iot_snapshot()->'devices')<>1 OR api.iot_snapshot()->'devices'->0->>'tenant_code'<>'iot-test-a' THEN RAISE EXCEPTION 'Cross-tenant data'; END IF;
END $$;
DO $$ BEGIN
 BEGIN
  PERFORM api.iot_device_config('TEMP-099','temperature','Test','',25,35,NULL,true,5,60);
  RAISE EXCEPTION 'Officer changed config';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SELECT set_config('request.jwt.claims','{"sub":"iot-test-leader","tenant_id":"iot-test-a","realm_access":{"roles":["leader"]}}',true);
SELECT api.iot_device_config('TEMP-099','temperature','Test','',25,35,40,true,5,60);
SELECT api.iot_retention(7);
RESET ROLE;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM quan_ly_thiet_bi.device_config WHERE tenant_id='99110000-0000-4000-8000-000000000001' AND device_id='TEMP-099' AND manual_value=40) THEN RAISE EXCEPTION 'Leader config missing'; END IF;
END $$;
-- Test the day-partitioned batch without deleting any data or contacting S3.
INSERT INTO quan_ly_thiet_bi.worker_binding(singleton,tenant_id) VALUES(true,'99110000-0000-4000-8000-000000000001') ON CONFLICT(singleton) DO UPDATE SET tenant_id=excluded.tenant_id;
DO $$ DECLARE j jsonb; n integer;
BEGIN
 j:=quan_ly_thiet_bi.claim_archive(100);
 IF j IS NULL OR jsonb_array_length(j->'event_ids')<>1 OR j->>'object_key' NOT LIKE '%/dataset=telemetry/%/job=%.parquet' THEN RAISE EXCEPTION 'Archive claim/day partition mismatch'; END IF;
 SELECT count(*) INTO n FROM quan_ly_thiet_bi.claim_workflow_starts();
 IF n<>1 THEN RAISE EXCEPTION 'Workflow queue missing incident'; END IF;
 SELECT count(*) INTO n FROM quan_ly_thiet_bi.claim_workflow_starts();
 IF n<>0 THEN RAISE EXCEPTION 'Workflow queue immediately reclaims leased item'; END IF;
END $$;
DELETE FROM public.tenant_modules WHERE tenant_id='99110000-0000-4000-8000-000000000001';
DO $$ BEGIN
 BEGIN
   PERFORM quan_ly_thiet_bi.ingest('iot-test-a','99110000-0000-4000-8000-000000000006','TEMP-001','temperature',40,now());
   RAISE EXCEPTION 'Disabled module accepted events';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;
ROLLBACK;
