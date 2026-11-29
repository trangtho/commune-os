-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Virtual IT/OT. Separate event deduplication survives deletion from the hot tier.
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.devices (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), device_id text NOT NULL,
 kind text NOT NULL CHECK (kind IN ('temperature','humidity','water','pm25')),
 value double precision NOT NULL, measured_at timestamptz NOT NULL, event_id uuid NOT NULL,
 last_seen timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(tenant_id,device_id)
);
ALTER TABLE quan_ly_thiet_bi.devices ADD COLUMN IF NOT EXISTS offline_alerted boolean NOT NULL DEFAULT false;
ALTER TABLE quan_ly_thiet_bi.devices ADD COLUMN IF NOT EXISTS above_latched boolean NOT NULL DEFAULT false;
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.event_ids (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), event_id uuid NOT NULL, PRIMARY KEY(tenant_id,event_id)
);
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.telemetry (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), event_id uuid NOT NULL, device_id text NOT NULL,
 kind text NOT NULL, value double precision NOT NULL, measured_at timestamptz NOT NULL,
 received_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(tenant_id,event_id)
);
CREATE INDEX IF NOT EXISTS iot_telemetry_time ON quan_ly_thiet_bi.telemetry(tenant_id,measured_at,event_id);
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.archives (
 id uuid PRIMARY KEY, tenant_id uuid NOT NULL REFERENCES public.tenants(id), object_key text NOT NULL UNIQUE,
 sha256 text NOT NULL CHECK (sha256 ~ '^[a-f0-9]{64}$'), row_count integer NOT NULL CHECK(row_count>0),
 min_time timestamptz NOT NULL, max_time timestamptz NOT NULL, archived_at timestamptz NOT NULL DEFAULT now(),
 schema_version integer NOT NULL DEFAULT 1, source_dataset text NOT NULL DEFAULT 'quan_ly_thiet_bi.telemetry'
);
ALTER TABLE quan_ly_thiet_bi.items ADD COLUMN IF NOT EXISTS device_id text;
CREATE UNIQUE INDEX IF NOT EXISTS iot_one_open_incident ON quan_ly_thiet_bi.items(tenant_id,device_id) WHERE status NOT IN ('approved','rejected') AND device_id IS NOT NULL;
-- Staff in the tenant can see simulated incidents; SDK's non-simulated items retain their original visibility.
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.installed() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT EXISTS (SELECT 1 FROM public.core_modules WHERE name='quan-ly-thiet-bi')
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.installed() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION quan_ly_thiet_bi.installed() TO "commune-app";
DROP POLICY IF EXISTS items_doc ON quan_ly_thiet_bi.items;
CREATE POLICY items_doc ON quan_ly_thiet_bi.items FOR SELECT TO "commune-app" USING (
 (public.is_sys_admin() AND quan_ly_thiet_bi.installed()) OR
 (tenant_id=(SELECT t.id FROM public.tenants t WHERE t.code=public.current_tenant_code() AND t.status='active' AND public.tenant_has_module(t.id,'quan-ly-thiet-bi'))
 AND (public.has_role('leader') OR staff_id=public.current_staff_id() OR (device_id IS NOT NULL AND public.has_role('officer'))))
);
-- Internal API is not exposed via PostgREST (schema not api). Only the dedicated worker gets EXECUTE.
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.enabled_tenant(p_code text) RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT id FROM public.tenants WHERE code=p_code AND status='active' AND public.tenant_has_module(id,'quan-ly-thiet-bi')
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.enabled_tenant(text) FROM PUBLIC;
-- The optional service account is bound to one enabled tenant by the owner-only setup script.
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.worker_binding (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton), tenant_id uuid NOT NULL REFERENCES public.tenants(id)
);
REVOKE ALL ON quan_ly_thiet_bi.worker_binding FROM PUBLIC;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.worker_tenant() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT b.tenant_id FROM quan_ly_thiet_bi.worker_binding b JOIN public.tenants t ON t.id=b.tenant_id
 WHERE t.status='active' AND public.tenant_has_module(t.id,'quan-ly-thiet-bi')
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.worker_tenant() FROM PUBLIC;

-- Configuration is distinct from observed state. All controls remain tenant-scoped.
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.device_config (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), device_id text NOT NULL CHECK(device_id ~ '^[A-Z0-9-]{1,48}$'),
 kind text NOT NULL CHECK(kind IN ('temperature','humidity','water','pm25')),
 label text NOT NULL CHECK(length(label) BETWEEN 1 AND 100), location text NOT NULL DEFAULT '' CHECK(length(location)<=100),
 normal_value double precision NOT NULL, threshold double precision NOT NULL, manual_value double precision,
 enabled boolean NOT NULL DEFAULT true, interval_seconds integer NOT NULL DEFAULT 5 CHECK(interval_seconds BETWEEN 2 AND 60),
 cooldown_seconds integer NOT NULL DEFAULT 60 CHECK(cooldown_seconds BETWEEN 10 AND 3600),
 created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(tenant_id,device_id)
);
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.hourly_metrics (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), device_id text NOT NULL, kind text NOT NULL,
 bucket timestamptz NOT NULL, samples bigint NOT NULL, sum_value double precision NOT NULL,
 min_value double precision NOT NULL,max_value double precision NOT NULL, PRIMARY KEY(tenant_id,device_id,kind,bucket)
);
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.archive_policy (
 tenant_id uuid PRIMARY KEY REFERENCES public.tenants(id), hot_days integer NOT NULL CHECK(hot_days BETWEEN 1 AND 365)
);
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.archive_jobs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES public.tenants(id),
 event_ids uuid[] NOT NULL CHECK(cardinality(event_ids) BETWEEN 1 AND 5000), cutoff timestamptz NOT NULL,
 state text NOT NULL DEFAULT 'pending' CHECK(state IN ('pending','failed','committed')),
 attempts integer NOT NULL DEFAULT 1, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 error_code text, sha256 text, row_count integer
);
CREATE UNIQUE INDEX IF NOT EXISTS iot_active_archive_job ON quan_ly_thiet_bi.archive_jobs(tenant_id) WHERE state<>'committed';
REVOKE ALL ON quan_ly_thiet_bi.device_config,quan_ly_thiet_bi.hourly_metrics,quan_ly_thiet_bi.archive_policy,quan_ly_thiet_bi.archive_jobs FROM PUBLIC;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.valid_value(k text,v double precision) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(CASE k WHEN 'temperature' THEN v BETWEEN -40 AND 100 WHEN 'humidity' THEN v BETWEEN 0 AND 100 WHEN 'water' THEN v BETWEEN 0 AND 10 WHEN 'pm25' THEN v BETWEEN 0 AND 1000 ELSE false END,false)
$$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.seed_devices(t uuid) RETURNS void LANGUAGE sql SET search_path=pg_catalog,public AS $$
 INSERT INTO quan_ly_thiet_bi.device_config(tenant_id,device_id,kind,label,normal_value,threshold)
 VALUES(t,'TEMP-001','temperature','Phòng máy chủ',27.5,35),(t,'HUM-001','humidity','Kho hồ sơ',65,85),(t,'WATER-001','water','Thoát nước',0.8,1.5),(t,'AIR-001','pm25','Môi trường',20,75) ON CONFLICT DO NOTHING
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.seed_devices(uuid) FROM PUBLIC;
CREATE OR REPLACE FUNCTION api.iot_device_config(p_device text,p_kind text,p_label text,p_location text,p_normal double precision,p_threshold double precision,p_manual double precision,p_enabled boolean,p_interval integer,p_cooldown integer) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.enabled_tenant(public.require_module('quan-ly-thiet-bi')); old_kind text;
BEGIN
 IF t IS NULL OR NOT public.has_role('leader') THEN RAISE EXCEPTION 'Leader required' USING ERRCODE='42501'; END IF;
 IF p_device IS NULL OR p_device !~ '^[A-Z0-9-]{1,48}$' OR NOT quan_ly_thiet_bi.valid_value(p_kind,p_normal) OR NOT quan_ly_thiet_bi.valid_value(p_kind,p_threshold) OR (p_manual IS NOT NULL AND NOT quan_ly_thiet_bi.valid_value(p_kind,p_manual)) THEN RAISE EXCEPTION 'Invalid device configuration' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtext(t::text||':device-config'));
 SELECT kind INTO old_kind FROM quan_ly_thiet_bi.device_config WHERE tenant_id=t AND device_id=p_device;
 IF (p_device='TEMP-001' AND p_kind<>'temperature') OR (p_device='HUM-001' AND p_kind<>'humidity') OR (p_device='WATER-001' AND p_kind<>'water') OR (p_device='AIR-001' AND p_kind<>'pm25') THEN RAISE EXCEPTION 'Reserved default device kind' USING ERRCODE='22023'; END IF;
 IF old_kind IS NOT NULL AND old_kind<>p_kind THEN RAISE EXCEPTION 'Device kind is immutable' USING ERRCODE='22023'; END IF;
 IF old_kind IS NULL AND (SELECT count(*) FROM quan_ly_thiet_bi.device_config WHERE tenant_id=t)>=100 THEN RAISE EXCEPTION 'Device limit 100' USING ERRCODE='22023'; END IF;
 INSERT INTO quan_ly_thiet_bi.device_config(tenant_id,device_id,kind,label,location,normal_value,threshold,manual_value,enabled,interval_seconds,cooldown_seconds)
 VALUES(t,p_device,p_kind,p_label,p_location,p_normal,p_threshold,p_manual,p_enabled,p_interval,p_cooldown)
 ON CONFLICT(tenant_id,device_id) DO UPDATE SET label=excluded.label,location=excluded.location,normal_value=excluded.normal_value,threshold=excluded.threshold,manual_value=excluded.manual_value,enabled=excluded.enabled,interval_seconds=excluded.interval_seconds,cooldown_seconds=excluded.cooldown_seconds;
 PERFORM public.ledger_record(t,'IOT:'||p_device,'iot_config',public.current_staff_name(),'Virtual device configuration changed',now());
 RETURN jsonb_build_object('device_id',p_device);
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.simulator_config() RETURNS SETOF quan_ly_thiet_bi.device_config
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT * FROM quan_ly_thiet_bi.device_config WHERE tenant_id=quan_ly_thiet_bi.worker_tenant() AND enabled ORDER BY device_id LIMIT 100
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.simulator_config() FROM PUBLIC;
REVOKE ALL ON FUNCTION api.iot_device_config(text,text,text,text,double precision,double precision,double precision,boolean,integer,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_device_config(text,text,text,text,double precision,double precision,double precision,boolean,integer,integer) TO "commune-app";
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.ingest(p_code text,p_event uuid,p_device text,p_kind text,p_value double precision,p_time timestamptz)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid := quan_ly_thiet_bi.enabled_tenant(p_code); threshold double precision; incident text; changed integer; latched boolean; cfg quan_ly_thiet_bi.device_config%ROWTYPE;
BEGIN
 IF t IS NULL OR (session_user='communeos_iot' AND t IS DISTINCT FROM quan_ly_thiet_bi.worker_tenant()) THEN RAISE EXCEPTION 'Tenant/module inactive or worker not bound' USING ERRCODE='42501'; END IF;
 IF p_event IS NULL OR p_device IS NULL OR p_device !~ '^[A-Z0-9-]{1,48}$' OR p_time IS NULL OR p_time>now()+interval '2 minutes' OR p_value IS NULL THEN RAISE EXCEPTION 'Invalid event'; END IF;
 SELECT * INTO cfg FROM quan_ly_thiet_bi.device_config WHERE tenant_id=t AND device_id=p_device AND kind=p_kind AND enabled;
 IF NOT FOUND OR NOT quan_ly_thiet_bi.valid_value(p_kind,p_value) THEN RAISE EXCEPTION 'Unregistered/disabled device or invalid reading' USING ERRCODE='22023'; END IF;
 threshold:=cfg.threshold;
 INSERT INTO quan_ly_thiet_bi.event_ids VALUES(t,p_event) ON CONFLICT DO NOTHING;
 IF NOT FOUND THEN RETURN jsonb_build_object('duplicate',true); END IF;
 INSERT INTO quan_ly_thiet_bi.telemetry(tenant_id,event_id,device_id,kind,value,measured_at) VALUES(t,p_event,p_device,p_kind,p_value,p_time);
 INSERT INTO quan_ly_thiet_bi.hourly_metrics AS h(tenant_id,device_id,kind,bucket,samples,sum_value,min_value,max_value)
 VALUES(t,p_device,p_kind,date_trunc('hour',p_time,'UTC'),1,p_value,p_value,p_value)
 ON CONFLICT(tenant_id,device_id,kind,bucket) DO UPDATE SET samples=h.samples+1,sum_value=h.sum_value+excluded.sum_value,min_value=least(h.min_value,excluded.min_value),max_value=greatest(h.max_value,excluded.max_value);
 INSERT INTO quan_ly_thiet_bi.devices(tenant_id,device_id,kind,value,measured_at,event_id) VALUES(t,p_device,p_kind,p_value,p_time,p_event)
 ON CONFLICT(tenant_id,device_id) DO UPDATE SET value=excluded.value, measured_at=excluded.measured_at,event_id=excluded.event_id,last_seen=CASE WHEN excluded.measured_at>now()-interval '2 minutes' THEN now() ELSE devices.last_seen END,offline_alerted=CASE WHEN excluded.measured_at>now()-interval '2 minutes' THEN false ELSE devices.offline_alerted END
 WHERE (excluded.measured_at,excluded.event_id)>(devices.measured_at,devices.event_id) AND devices.kind=excluded.kind;
 GET DIAGNOSTICS changed=ROW_COUNT;
 -- Backfill is never allowed to trigger an incident. Lock per device prevents double-open incidents.
 IF changed=1 AND p_time>now()-interval '2 minutes' THEN
   SELECT above_latched INTO latched FROM quan_ly_thiet_bi.devices WHERE tenant_id=t AND device_id=p_device;
   IF p_value<threshold THEN UPDATE quan_ly_thiet_bi.devices SET above_latched=false WHERE tenant_id=t AND device_id=p_device; END IF;
 END IF;
 IF changed=1 AND NOT coalesce(latched,false) AND p_value>=threshold AND p_time>now()-interval '2 minutes' THEN
   PERFORM pg_advisory_xact_lock(hashtext(t::text || ':' || p_device));
   IF NOT EXISTS (SELECT 1 FROM quan_ly_thiet_bi.items WHERE tenant_id=t AND device_id=p_device AND (status NOT IN ('approved','rejected') OR created_at>now()-make_interval(secs=>cfg.cooldown_seconds))) THEN
     incident:='QLTB-'||to_char(now(),'YYYYMMDD')||'-'||upper(encode(public.gen_random_bytes(3),'hex'));
     INSERT INTO quan_ly_thiet_bi.items(id,tenant_id,staff_id,staff_name,title,detail,device_id)
     VALUES(incident,t,'iot-simulator','IoT Simulator','Cảnh báo '||p_device,p_kind||' = '||p_value::text,p_device);
     PERFORM public.ledger_record(t,incident,'submitted','IoT Simulator',p_kind||' = '||p_value::text,now());
     UPDATE quan_ly_thiet_bi.devices SET above_latched=true WHERE tenant_id=t AND device_id=p_device;
   END IF;
 END IF;
 RETURN jsonb_build_object('duplicate',false,'incident',incident);
END $$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.ingest(text,uuid,text,text,double precision,timestamptz) FROM PUBLIC;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.check_offline() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.worker_tenant(); d record; incident text; n integer:=0;
BEGIN
 IF t IS NULL THEN RAISE EXCEPTION 'Module disabled' USING ERRCODE='42501'; END IF;
 FOR d IN SELECT x.device_id FROM quan_ly_thiet_bi.devices x JOIN quan_ly_thiet_bi.device_config c USING(tenant_id,device_id)
 WHERE x.tenant_id=t AND c.enabled AND NOT x.offline_alerted AND x.last_seen < now()-make_interval(secs=>greatest(60,c.interval_seconds*3)) AND x.measured_at>x.last_seen-interval '2 minutes'
 ORDER BY x.device_id FOR UPDATE OF x SKIP LOCKED LOOP
   PERFORM pg_advisory_xact_lock(hashtext(t::text||':'||d.device_id));
   IF NOT EXISTS (SELECT 1 FROM quan_ly_thiet_bi.items WHERE tenant_id=t AND device_id=d.device_id AND status NOT IN ('approved','rejected')) THEN
     incident:='QLTB-'||to_char(now(),'YYYYMMDD')||'-'||upper(encode(public.gen_random_bytes(3),'hex'));
     INSERT INTO quan_ly_thiet_bi.items(id,tenant_id,staff_id,staff_name,title,detail,device_id) VALUES(incident,t,'iot-simulator','IoT Simulator','Mất kết nối '||d.device_id,'Không nhận được dữ liệu đúng chu kỳ',d.device_id);
     PERFORM public.ledger_record(t,incident,'submitted','IoT Simulator','Heartbeat timeout',now());
     UPDATE quan_ly_thiet_bi.devices SET offline_alerted=true WHERE tenant_id=t AND device_id=d.device_id;
     n:=n+1;
   END IF;
 END LOOP;
 RETURN n;
END $$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.check_offline() FROM PUBLIC;
-- Expose read-only projections through secured functions, never grant staff access to raw tables.
CREATE OR REPLACE FUNCTION api.iot_snapshot() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid; admin boolean:=public.is_sys_admin();
BEGIN
 IF NOT admin THEN
   IF NOT (public.has_role('leader') OR public.has_role('officer')) THEN RAISE EXCEPTION 'Staff required' USING ERRCODE='42501'; END IF;
   t:=quan_ly_thiet_bi.enabled_tenant(public.require_module('quan-ly-thiet-bi'));
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.core_modules WHERE name='quan-ly-thiet-bi') THEN RAISE EXCEPTION 'Module inactive' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('hot_days',(SELECT hot_days FROM quan_ly_thiet_bi.archive_policy WHERE tenant_id=t),'config',coalesce((SELECT jsonb_agg(to_jsonb(c)-'tenant_id') FROM quan_ly_thiet_bi.device_config c WHERE c.tenant_id=t),'[]'), 'devices',coalesce((SELECT jsonb_agg(to_jsonb(d)) FROM (SELECT x.device_id,x.kind,x.value,x.measured_at,x.last_seen,tn.code AS tenant_code FROM quan_ly_thiet_bi.devices x JOIN public.tenants tn ON tn.id=x.tenant_id WHERE (admin OR x.tenant_id=t) AND tn.status='active' AND public.tenant_has_module(tn.id,'quan-ly-thiet-bi') ORDER BY x.device_id LIMIT 500) d),'[]'),
 'inventory',coalesce((SELECT jsonb_agg(to_jsonb(v)) FROM (SELECT c.device_id,c.kind,c.label,c.location,c.enabled,c.threshold,c.interval_seconds,x.value,x.measured_at,x.last_seen,
 CASE WHEN NOT c.enabled THEN 'disabled' WHEN x.last_seen IS NULL OR x.measured_at<=x.last_seen-interval '2 minutes' THEN 'waiting' WHEN x.last_seen<now()-make_interval(secs=>greatest(60,c.interval_seconds*3)) THEN 'offline' ELSE 'online' END AS connection_state,
 CASE WHEN x.value IS NULL THEN 'unknown' WHEN x.value>=c.threshold THEN 'warning' ELSE 'normal' END AS health_state
 FROM quan_ly_thiet_bi.device_config c LEFT JOIN quan_ly_thiet_bi.devices x USING(tenant_id,device_id) WHERE c.tenant_id=t ORDER BY c.device_id) v),'[]'),
 'incidents',coalesce((SELECT jsonb_agg(to_jsonb(i)) FROM (SELECT x.id,x.title,x.detail,x.status,x.device_id,x.created_at,tn.code AS tenant_code FROM quan_ly_thiet_bi.items x JOIN public.tenants tn ON tn.id=x.tenant_id WHERE x.device_id IS NOT NULL AND (admin OR x.tenant_id=t) AND tn.status='active' AND public.tenant_has_module(tn.id,'quan-ly-thiet-bi') ORDER BY x.created_at DESC LIMIT 100) i),'[]'),
 'warm',coalesce((SELECT jsonb_agg(to_jsonb(w)) FROM (SELECT device_id,kind,bucket,samples,min_value,max_value,sum_value/samples AS avg FROM quan_ly_thiet_bi.hourly_metrics WHERE tenant_id=t ORDER BY bucket DESC LIMIT 200) w),'[]'),
 'jobs',coalesce((SELECT jsonb_agg(to_jsonb(j)) FROM (SELECT id,state,attempts,created_at,updated_at,error_code,cardinality(event_ids) AS rows FROM quan_ly_thiet_bi.archive_jobs WHERE tenant_id=t ORDER BY created_at DESC LIMIT 100) j),'[]'),
 'hot_rows',(SELECT count(*) FROM quan_ly_thiet_bi.telemetry x JOIN public.tenants tn ON tn.id=x.tenant_id WHERE (admin OR x.tenant_id=t) AND tn.status='active' AND public.tenant_has_module(tn.id,'quan-ly-thiet-bi')),
 'archives',coalesce((SELECT jsonb_agg(to_jsonb(a)) FROM (SELECT x.id,x.row_count,x.min_time,x.max_time,x.archived_at,x.sha256,x.source_dataset,x.schema_version,tn.code AS tenant_code FROM quan_ly_thiet_bi.archives x JOIN public.tenants tn ON tn.id=x.tenant_id WHERE (admin OR x.tenant_id=t) AND tn.status='active' AND public.tenant_has_module(tn.id,'quan-ly-thiet-bi') ORDER BY x.archived_at DESC LIMIT 100) a),'[]'));
END $$;
CREATE OR REPLACE FUNCTION api.iot_stats_by_kind(p_days int) RETURNS json LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE snap jsonb:=api.iot_snapshot();
BEGIN RETURN coalesce((SELECT json_agg(json_build_object('label',kind,'value',n)) FROM (SELECT d->>'kind' AS kind,count(*) AS n FROM jsonb_array_elements(snap->'devices') d WHERE (d->>'measured_at')::timestamptz >= now()-make_interval(days=>greatest(1,least(coalesce(p_days,30),90))) GROUP BY 1) q),'[]'::json); END $$;
REVOKE ALL ON FUNCTION api.iot_snapshot(),api.iot_stats_by_kind(int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_snapshot(),api.iot_stats_by_kind(int) TO "commune-app";
NOTIFY pgrst,'reload schema';
