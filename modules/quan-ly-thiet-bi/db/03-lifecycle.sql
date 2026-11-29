-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Worker can request a bounded batch; only exact registered IDs can be removed at commit.
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.claim_archive(p_limit integer) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.worker_tenant(); j quan_ly_thiet_bi.archive_jobs%ROWTYPE; ids uuid[]; cutoff_time timestamptz; first_day date;
BEGIN
 IF t IS NULL THEN RAISE EXCEPTION 'Module disabled' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtext('iot-claim:'||t::text));
 SELECT * INTO j FROM quan_ly_thiet_bi.archive_jobs WHERE tenant_id=t AND state<>'committed';
 IF FOUND THEN
   IF j.state='failed' AND j.updated_at+make_interval(secs=>least(120,15*power(2,least(j.attempts-1,3))::integer))>now() THEN RETURN NULL; END IF;
   UPDATE quan_ly_thiet_bi.archive_jobs SET state='pending',attempts=attempts+1,updated_at=now(),error_code=NULL WHERE id=j.id;
 ELSE
   SELECT now()-make_interval(days=>hot_days) INTO cutoff_time FROM quan_ly_thiet_bi.archive_policy WHERE tenant_id=t;
   IF cutoff_time IS NULL THEN RAISE EXCEPTION 'Missing archive policy'; END IF;
   SELECT (min(measured_at) AT TIME ZONE 'UTC')::date INTO first_day FROM quan_ly_thiet_bi.telemetry WHERE tenant_id=t AND measured_at<cutoff_time;
   SELECT array_agg(event_id ORDER BY measured_at,event_id) INTO ids FROM (SELECT event_id,measured_at FROM quan_ly_thiet_bi.telemetry WHERE tenant_id=t AND measured_at<cutoff_time AND measured_at>=(first_day::timestamp AT TIME ZONE 'UTC') AND measured_at<((first_day+1)::timestamp AT TIME ZONE 'UTC') ORDER BY measured_at,event_id LIMIT greatest(1,least(p_limit,5000))) q;
   IF ids IS NULL THEN RETURN NULL; END IF;
   INSERT INTO quan_ly_thiet_bi.archive_jobs(tenant_id,event_ids,cutoff) VALUES(t,ids,cutoff_time) RETURNING * INTO j;
 END IF;
 SELECT (min(measured_at) AT TIME ZONE 'UTC')::date INTO first_day FROM quan_ly_thiet_bi.telemetry WHERE tenant_id=t AND event_id=ANY(j.event_ids);
 RETURN jsonb_build_object('id',j.id,'event_ids',j.event_ids,'cutoff',j.cutoff,'object_key','tenant='||t::text||'/dataset=telemetry/'||to_char(first_day,'YYYY/MM/DD')||'/job='||j.id::text||'.parquet');
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.commit_archive(p_job uuid,p_digest text,p_count integer) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.worker_tenant(); j quan_ly_thiet_bi.archive_jobs%ROWTYPE; n integer; lo timestamptz; hi timestamptz;
BEGIN
 IF t IS NULL THEN RAISE EXCEPTION 'Module disabled' USING ERRCODE='42501'; END IF;
 SELECT * INTO j FROM quan_ly_thiet_bi.archive_jobs WHERE id=p_job AND tenant_id=t FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown archive job' USING ERRCODE='42501'; END IF;
 IF j.state='committed' THEN IF j.sha256=p_digest AND j.row_count=p_count THEN RETURN j.row_count; END IF; RAISE EXCEPTION 'Already committed'; END IF;
 IF p_digest IS NULL OR p_digest !~ '^[a-f0-9]{64}$' OR p_count IS DISTINCT FROM cardinality(j.event_ids) THEN RAISE EXCEPTION 'Invalid verification metadata'; END IF;
 SELECT count(*),min(measured_at),max(measured_at) INTO n,lo,hi FROM quan_ly_thiet_bi.telemetry WHERE tenant_id=t AND event_id=ANY(j.event_ids) AND measured_at<j.cutoff;
 IF n<>p_count THEN RAISE EXCEPTION 'Archive batch mismatch'; END IF;
 INSERT INTO quan_ly_thiet_bi.archives(id,tenant_id,object_key,sha256,row_count,min_time,max_time) VALUES(j.id,t,'tenant='||t::text||'/dataset=telemetry/'||to_char(lo AT TIME ZONE 'UTC','YYYY/MM/DD')||'/job='||j.id::text||'.parquet',p_digest,n,lo,hi);
 DELETE FROM quan_ly_thiet_bi.telemetry WHERE tenant_id=t AND event_id=ANY(j.event_ids) AND measured_at<j.cutoff;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>p_count THEN RAISE EXCEPTION 'Archive delete mismatch'; END IF;
 UPDATE quan_ly_thiet_bi.archive_jobs SET state='committed',sha256=p_digest,row_count=n,updated_at=now() WHERE id=j.id;
 RETURN n;
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.fail_archive(p_job uuid,p_error text) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 UPDATE quan_ly_thiet_bi.archive_jobs SET state='failed',error_code=left(p_error,100),updated_at=now() WHERE id=p_job AND tenant_id=quan_ly_thiet_bi.worker_tenant() AND state<>'committed'
$$;
CREATE OR REPLACE FUNCTION api.iot_retention(p_days integer) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.enabled_tenant(public.require_module('quan-ly-thiet-bi'));
BEGIN
 IF t IS NULL OR NOT public.has_role('leader') THEN RAISE EXCEPTION 'Leader required' USING ERRCODE='42501'; END IF;
 INSERT INTO quan_ly_thiet_bi.archive_policy VALUES(t,p_days) ON CONFLICT(tenant_id) DO UPDATE SET hot_days=excluded.hot_days;
 RETURN jsonb_build_object('hot_days',p_days);
END $$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.claim_archive(integer),quan_ly_thiet_bi.commit_archive(uuid,text,integer),quan_ly_thiet_bi.fail_archive(uuid,text),api.iot_retention(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_retention(integer) TO "commune-app";
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.archive_for_event(p_event uuid) RETURNS TABLE(object_key text,sha256 text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 SELECT a.object_key,a.sha256 FROM quan_ly_thiet_bi.archives a JOIN quan_ly_thiet_bi.archive_jobs j ON a.id=j.id AND a.tenant_id=j.tenant_id WHERE a.tenant_id=quan_ly_thiet_bi.worker_tenant() AND j.state='committed' AND p_event=ANY(j.event_ids)
$$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.worker_hot_days() RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$ SELECT hot_days FROM quan_ly_thiet_bi.archive_policy WHERE tenant_id=quan_ly_thiet_bi.worker_tenant() $$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.archive_for_event(uuid),quan_ly_thiet_bi.worker_hot_days() FROM PUBLIC;
-- Bounded cold query queue. Users choose only UTC time bounds, never SQL or object paths.
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.history_queries (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL REFERENCES public.tenants(id),
 start_time timestamptz NOT NULL, end_time timestamptz NOT NULL CHECK(end_time>start_time AND end_time-start_time<=interval '31 days'),
 requested_by text NOT NULL, state text NOT NULL DEFAULT 'pending' CHECK(state IN ('pending','running','done','failed')),
 result jsonb, error_code text, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS iot_one_active_query ON quan_ly_thiet_bi.history_queries(tenant_id) WHERE state IN ('pending','running');
REVOKE ALL ON quan_ly_thiet_bi.history_queries FROM PUBLIC;
CREATE OR REPLACE FUNCTION api.iot_history_request(p_start timestamptz,p_end timestamptz) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.enabled_tenant(public.require_module('quan-ly-thiet-bi')); q uuid;
BEGIN
 IF t IS NULL OR NOT (public.has_role('leader') OR public.has_role('officer')) THEN RAISE EXCEPTION 'Staff required' USING ERRCODE='42501'; END IF;
 IF t IS DISTINCT FROM quan_ly_thiet_bi.worker_tenant() THEN RAISE EXCEPTION 'No worker bound to this tenant' USING ERRCODE='42501'; END IF;
 IF p_start IS NULL OR p_end IS NULL OR NOT isfinite(p_start) OR NOT isfinite(p_end) OR p_end<=p_start OR p_end-p_start>interval '31 days' THEN RAISE EXCEPTION 'Choose an interval up to 31 days' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtext('iot-query:'||t::text));
 IF EXISTS(SELECT 1 FROM quan_ly_thiet_bi.history_queries WHERE tenant_id=t AND state IN ('pending','running')) THEN RAISE EXCEPTION 'A query is already pending' USING ERRCODE='23505'; END IF;
 IF EXISTS(SELECT 1 FROM quan_ly_thiet_bi.history_queries WHERE tenant_id=t AND created_at>now()-interval '10 seconds') THEN RAISE EXCEPTION 'Wait before another query' USING ERRCODE='22023'; END IF;
 INSERT INTO quan_ly_thiet_bi.history_queries(tenant_id,start_time,end_time,requested_by) VALUES(t,p_start,p_end,public.current_staff_id()) RETURNING id INTO q;
 RETURN jsonb_build_object('id',q);
END $$;
CREATE OR REPLACE FUNCTION api.iot_history_results() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.enabled_tenant(public.require_module('quan-ly-thiet-bi'));
BEGIN
 IF t IS NULL OR NOT (public.has_role('leader') OR public.has_role('officer')) THEN RAISE EXCEPTION 'Staff required' USING ERRCODE='42501'; END IF;
 RETURN coalesce((SELECT jsonb_agg(to_jsonb(q)) FROM (SELECT id,start_time,end_time,state,result,error_code,created_at FROM quan_ly_thiet_bi.history_queries WHERE tenant_id=t ORDER BY created_at DESC LIMIT 10) q),'[]');
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.claim_history() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.worker_tenant(); q quan_ly_thiet_bi.history_queries%ROWTYPE;
BEGIN
 IF t IS NULL THEN RAISE EXCEPTION 'Module disabled' USING ERRCODE='42501'; END IF;
 SELECT * INTO q FROM quan_ly_thiet_bi.history_queries WHERE tenant_id=t AND state IN ('pending','running') ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE quan_ly_thiet_bi.history_queries SET state='running',updated_at=now() WHERE id=q.id;
 RETURN jsonb_build_object('id',q.id,'start',q.start_time,'end',q.end_time);
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.finish_history(p_id uuid,p_result jsonb,p_error text) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 UPDATE quan_ly_thiet_bi.history_queries SET state=CASE WHEN p_error IS NULL THEN 'done' ELSE 'failed' END,result=CASE WHEN p_error IS NULL THEN p_result ELSE NULL END,error_code=left(p_error,100),updated_at=now() WHERE id=p_id AND tenant_id=quan_ly_thiet_bi.worker_tenant() AND state='running' AND (p_result IS NULL OR octet_length(p_result::text)<=32768)
$$;
REVOKE ALL ON FUNCTION api.iot_history_request(timestamptz,timestamptz),api.iot_history_results(),quan_ly_thiet_bi.claim_history(),quan_ly_thiet_bi.finish_history(uuid,jsonb,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_history_request(timestamptz,timestamptz),api.iot_history_results() TO "commune-app";
NOTIFY pgrst,'reload schema';

-- Durable module-local workflow startup queue. No changes to shared Orchestrator.
CREATE TABLE IF NOT EXISTS quan_ly_thiet_bi.workflow_start (
 tenant_id uuid NOT NULL REFERENCES public.tenants(id), item_id text NOT NULL,
 attempts integer NOT NULL DEFAULT 0, state text NOT NULL DEFAULT 'pending' CHECK(state IN ('pending','retry','synced','closed')),
 next_attempt timestamptz NOT NULL DEFAULT now(), last_error text, updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(tenant_id,item_id)
);
REVOKE ALL ON quan_ly_thiet_bi.workflow_start FROM PUBLIC;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.claim_workflow_starts() RETURNS TABLE(item_id text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE t uuid:=quan_ly_thiet_bi.worker_tenant();
BEGIN
 IF t IS NULL THEN RAISE EXCEPTION 'Module disabled' USING ERRCODE='42501'; END IF;
 INSERT INTO quan_ly_thiet_bi.workflow_start(tenant_id,item_id) SELECT t,i.id FROM quan_ly_thiet_bi.items i WHERE i.tenant_id=t AND i.device_id IS NOT NULL AND i.status='submitted' ON CONFLICT DO NOTHING;
 UPDATE quan_ly_thiet_bi.workflow_start w SET state='closed',updated_at=now() WHERE w.tenant_id=t AND w.state IN ('pending','retry') AND NOT EXISTS(SELECT 1 FROM quan_ly_thiet_bi.items i WHERE i.tenant_id=t AND i.id=w.item_id AND i.status='submitted');
 RETURN QUERY WITH due AS (SELECT w.item_id FROM quan_ly_thiet_bi.workflow_start w WHERE w.tenant_id=t AND w.state IN ('pending','retry') AND w.next_attempt<=now() ORDER BY w.next_attempt,w.item_id LIMIT 5 FOR UPDATE SKIP LOCKED)
 UPDATE quan_ly_thiet_bi.workflow_start w SET attempts=w.attempts+1,state='retry',next_attempt=now()+interval '2 minutes',updated_at=now() FROM due WHERE w.tenant_id=t AND w.item_id=due.item_id RETURNING w.item_id;
END $$;
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.finish_workflow_start(p_id text,p_ok boolean,p_error text) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
 UPDATE quan_ly_thiet_bi.workflow_start SET state=CASE WHEN p_ok THEN 'synced' ELSE 'retry' END,
 next_attempt=now()+make_interval(secs=>least(300,15*power(2,least(attempts,5))::integer)),last_error=CASE WHEN p_ok THEN NULL ELSE left(p_error,100) END,updated_at=now()
 WHERE tenant_id=quan_ly_thiet_bi.worker_tenant() AND item_id=p_id AND state='retry'
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.claim_workflow_starts(),quan_ly_thiet_bi.finish_workflow_start(text,boolean,text) FROM PUBLIC;
