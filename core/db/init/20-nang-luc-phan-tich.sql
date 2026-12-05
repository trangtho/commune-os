-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Read-only aggregate analytics from the existing ledger; no actor, note or object ID is returned.
-- Closed calendar days avoid treating today's partial observations as a complete day.
CREATE INDEX IF NOT EXISTS ledger_created_tenant_idx ON public.ledger_entries (created_at, tenant_id);

CREATE OR REPLACE FUNCTION public.analysis_scope(p_tenant text) RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE own_code text;
BEGIN
  IF public.is_sys_admin() THEN
    IF p_tenant IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.tenants WHERE code = p_tenant) THEN
      RAISE EXCEPTION 'Unknown organization' USING ERRCODE = '22023';
    END IF;
    RETURN p_tenant;
  END IF;
  own_code := public.require_leader();
  IF p_tenant IS NOT NULL AND p_tenant <> own_code THEN
    RAISE EXCEPTION 'Organization scope denied' USING ERRCODE = '42501';
  END IF;
  RETURN own_code;
END $$;
REVOKE ALL ON FUNCTION public.analysis_scope(text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION api.analysis_process(p_days int DEFAULT 30, p_tenant text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  scope text := public.analysis_scope(p_tenant);
  days int := least(greatest(coalesce(p_days, 30), 1), 90);
  tz text := public.ops_timezone();
  last_day date := (now() AT TIME ZONE public.ops_timezone())::date;
  first_day date := last_day - days;
  result jsonb;
BEGIN
  -- Scope by tenant AND object ID. The ledger lacks an immutable workflow-version field;
  -- these are observed audit transitions, NOT proven BPMN transitions or compliance.
  WITH finals AS (
    SELECT DISTINCT unnest(w.final) AS action FROM public.core_workflows w
    JOIN public.core_modules m ON m.name = w.module
  ), entries AS MATERIALIZED (
    SELECT l.tenant_id, l.ref_id, l.seq, l.action, l.created_at
    FROM public.ledger_entries l JOIN public.tenants t ON t.id = l.tenant_id
    WHERE (scope IS NULL OR t.code = scope)
      AND l.created_at >= first_day::timestamp AT TIME ZONE tz
      AND l.created_at < last_day::timestamp AT TIME ZONE tz
  ), ordered AS (
    SELECT action, created_at, lag(action) OVER win AS previous,
      lag(created_at) OVER win AS previous_at
    FROM entries WINDOW win AS (PARTITION BY tenant_id, ref_id ORDER BY created_at, seq)
  ), edges AS (
    SELECT previous AS source, action AS target, count(*) AS count,
      round(avg(extract(epoch FROM created_at - previous_at) / 3600), 2) AS mean_hours,
      round((percentile_cont(0.9) WITHIN GROUP (ORDER BY extract(epoch FROM created_at - previous_at) / 3600))::numeric, 2) AS p90_hours
    FROM ordered WHERE previous IS NOT NULL GROUP BY previous, action
    ORDER BY count(*) DESC, previous, action LIMIT 50
  ), daily AS (
    SELECT d::date AS day,
      count(e.seq) FILTER (WHERE e.action = 'submitted') AS arrivals,
      count(e.seq) FILTER (WHERE e.action IN (SELECT action FROM finals)) AS completions
    FROM generate_series(first_day::timestamp, (last_day - 1)::timestamp, interval '1 day') d
    LEFT JOIN entries e ON (e.created_at AT TIME ZONE tz)::date = d::date GROUP BY d
  ), cases AS (
    SELECT tenant_id, ref_id, min(created_at) FILTER (WHERE action = 'submitted') AS started,
      min(created_at) FILTER (WHERE action IN (SELECT action FROM finals)) AS ended
    FROM entries GROUP BY tenant_id, ref_id
  )
  SELECT jsonb_build_object(
    'scope', scope, 'days', days, 'from', first_day, 'until_exclusive', last_day, 'timezone', tz,
    'source', 'ledger_entries', 'generated_at', now(),
    'events', (SELECT count(*) FROM entries),
    'completed_samples', (SELECT count(*) FROM cases WHERE ended >= started),
    'mean_cycle_hours', (SELECT round(avg(extract(epoch FROM ended - started) / 3600), 2) FROM cases WHERE ended >= started),
    'transitions', coalesce((SELECT jsonb_agg(to_jsonb(e) ORDER BY e.count DESC, e.source, e.target) FROM edges e), '[]'::jsonb),
    'daily', coalesce((SELECT jsonb_agg(to_jsonb(d) ORDER BY d.day) FROM daily d), '[]'::jsonb),
    'method', 'Observed audit events within window; includes non-workflow actions; completion convention uses registered final states')
  INTO result;
  RETURN result;
END $$;
REVOKE ALL ON FUNCTION api.analysis_process(int,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.analysis_process(int,text) TO "commune-app";

-- Conservative conflict detector: proposals for the same object from multiple active agents
-- are candidates for review, not proof of contradictory intent. Admin receives aggregates only.
CREATE OR REPLACE FUNCTION api.analysis_agent_queue(p_tenant text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE scope text := public.analysis_scope(p_tenant);
BEGIN
  RETURN (
    WITH pending AS (
      SELECT p.tenant_code, p.ref_id, p.module, p.agent, p.created_at, a.action_rpc, p.params
      FROM public.core_agent_proposals p JOIN public.core_agents a ON a.module=p.module AND a.name=p.agent
      JOIN public.tenants t ON t.code=p.tenant_code
      WHERE p.status='pending' AND a.enabled AND t.status='active'
        AND (scope IS NULL OR p.tenant_code=scope)
        AND (p.module='core' OR public.tenant_has_module(t.id,p.module))
    ), grouped AS (
      SELECT tenant_code, ref_id, count(*) AS proposals, min(created_at) AS oldest,
        count(DISTINCT jsonb_build_array(action_rpc,params)) AS action_variants
      FROM pending GROUP BY tenant_code, ref_id HAVING count(*)>1
    ), totals AS (
      SELECT tenant_code, count(*) AS overlapping_objects, sum(proposals) AS proposals,
        min(oldest) AS oldest FROM grouped GROUP BY tenant_code
    )
    SELECT jsonb_build_object('scope',scope,'generated_at',now(),
      'pending',(SELECT count(*) FROM pending),
      'overlapping_objects',(SELECT count(*) FROM grouped),
      'overlap_proposals',coalesce((SELECT sum(proposals) FROM grouped),0),
      'by_tenant',coalesce((SELECT jsonb_agg(to_jsonb(t) ORDER BY t.proposals DESC,t.tenant_code) FROM totals t),'[]'::jsonb),
      'review_groups',CASE WHEN NOT public.is_sys_admin() THEN coalesce((SELECT jsonb_agg(to_jsonb(g))
        FROM (SELECT ref_id,proposals,oldest,action_variants FROM grouped
          ORDER BY action_variants DESC,proposals DESC,oldest,ref_id LIMIT 100) g),'[]'::jsonb)
        ELSE '[]'::jsonb END)
  );
END $$;
REVOKE ALL ON FUNCTION api.analysis_agent_queue(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.analysis_agent_queue(text) TO "commune-app";
NOTIFY pgrst, 'reload schema';
COMMENT ON FUNCTION api.analysis_process(int,text) IS 'Phân tích cạnh và thời gian từ sổ ghi nhận theo ngày đã kết thúc; chỉ quản trị hoặc lãnh đạo đúng đơn vị.';
COMMENT ON FUNCTION api.analysis_agent_queue(text) IS 'Đề xuất tác tử chồng lấn: tổng hợp cho quản trị, nhóm cần rà soát cho lãnh đạo đúng đơn vị.';
