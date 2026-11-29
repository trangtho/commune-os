-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
\getenv worker_password IOT_DB_PASSWORD
\getenv tenant_code IOT_TENANT
SELECT 'CREATE ROLE communeos_iot LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='communeos_iot') \gexec
ALTER ROLE communeos_iot PASSWORD :'worker_password';
-- An absent or disabled tenant yields NULL and fails the NOT NULL constraint.
INSERT INTO quan_ly_thiet_bi.worker_binding(singleton,tenant_id) VALUES(true,quan_ly_thiet_bi.enabled_tenant(:'tenant_code'))
ON CONFLICT(singleton) DO NOTHING;
SELECT 1 / CASE WHEN quan_ly_thiet_bi.worker_tenant()=quan_ly_thiet_bi.enabled_tenant(:'tenant_code') THEN 1 ELSE 0 END;
GRANT USAGE ON SCHEMA quan_ly_thiet_bi TO communeos_iot;
GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.worker_tenant(),quan_ly_thiet_bi.enabled_tenant(text),quan_ly_thiet_bi.ingest(text,uuid,text,text,double precision,timestamptz) TO communeos_iot;
REVOKE DELETE ON quan_ly_thiet_bi.telemetry FROM communeos_iot;
GRANT SELECT ON quan_ly_thiet_bi.telemetry TO communeos_iot;
REVOKE INSERT ON quan_ly_thiet_bi.archives FROM communeos_iot;
GRANT SELECT ON quan_ly_thiet_bi.archives TO communeos_iot;
GRANT SELECT ON quan_ly_thiet_bi.items TO communeos_iot;
-- RLS grants the trusted worker only simulated incidents for retrying the existing BPMN startup.
DROP POLICY IF EXISTS iot_worker_incidents ON quan_ly_thiet_bi.items;
CREATE POLICY iot_worker_incidents ON quan_ly_thiet_bi.items FOR SELECT TO communeos_iot USING (device_id IS NOT NULL AND tenant_id=quan_ly_thiet_bi.worker_tenant());
ALTER TABLE quan_ly_thiet_bi.telemetry ENABLE ROW LEVEL SECURITY;
ALTER TABLE quan_ly_thiet_bi.archives ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS iot_worker_telemetry ON quan_ly_thiet_bi.telemetry;
CREATE POLICY iot_worker_telemetry ON quan_ly_thiet_bi.telemetry TO communeos_iot
 USING (tenant_id=quan_ly_thiet_bi.worker_tenant()) WITH CHECK (tenant_id=quan_ly_thiet_bi.worker_tenant());
DROP POLICY IF EXISTS iot_worker_archive ON quan_ly_thiet_bi.archives;
CREATE POLICY iot_worker_archive ON quan_ly_thiet_bi.archives TO communeos_iot
 USING (tenant_id=quan_ly_thiet_bi.worker_tenant()) WITH CHECK (tenant_id=quan_ly_thiet_bi.worker_tenant());

\getenv sim_password IOT_SIM_DB_PASSWORD
\getenv hot_days IOT_HOT_DAYS
SELECT 'CREATE ROLE communeos_iot_sim LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='communeos_iot_sim') \gexec
ALTER ROLE communeos_iot_sim PASSWORD :'sim_password';
GRANT USAGE ON SCHEMA quan_ly_thiet_bi TO communeos_iot_sim;
GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.simulator_config() TO communeos_iot_sim;
SELECT quan_ly_thiet_bi.seed_devices(quan_ly_thiet_bi.enabled_tenant(:'tenant_code'));
INSERT INTO quan_ly_thiet_bi.archive_policy VALUES(quan_ly_thiet_bi.enabled_tenant(:'tenant_code'),:'hot_days'::integer) ON CONFLICT DO NOTHING;
GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.claim_archive(integer),quan_ly_thiet_bi.commit_archive(uuid,text,integer),quan_ly_thiet_bi.fail_archive(uuid,text) TO communeos_iot;

GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.check_offline(),quan_ly_thiet_bi.archive_for_event(uuid),quan_ly_thiet_bi.worker_hot_days() TO communeos_iot;
GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.claim_history(),quan_ly_thiet_bi.finish_history(uuid,jsonb,text) TO communeos_iot;

GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.claim_workflow_starts(),quan_ly_thiet_bi.finish_workflow_start(text,boolean,text) TO communeos_iot;
