-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Deterministic priority indicator, not a probability of failure. No actuator commands.
CREATE INDEX IF NOT EXISTS iot_telemetry_device_time ON quan_ly_thiet_bi.telemetry(tenant_id,device_id,measured_at DESC);
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.risk_rows(p_tenant uuid)
RETURNS TABLE(device_id text, label text, incident_id text, score int, reason text, samples bigint, trend double precision)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
  WITH base AS (
    SELECT c.device_id,c.label,c.threshold,c.normal_value,c.interval_seconds,d.value,d.last_seen,d.measured_at,
      i.id AS incident_id,i.created_at,
      s.n,s.recent,s.older,
      (d.last_seen IS NOT NULL AND d.last_seen < now()-make_interval(secs=>greatest(60,c.interval_seconds*3))) AS offline,
      (d.measured_at IS NOT NULL AND d.measured_at >= now()-make_interval(secs=>greatest(60,c.interval_seconds*3))
        AND d.last_seen >= now()-make_interval(secs=>greatest(60,c.interval_seconds*3))) AS fresh
    FROM quan_ly_thiet_bi.device_config c
    JOIN public.tenants t ON t.id=c.tenant_id AND t.status='active'
    LEFT JOIN quan_ly_thiet_bi.devices d USING(tenant_id,device_id)
    LEFT JOIN quan_ly_thiet_bi.items i ON i.tenant_id=c.tenant_id AND i.device_id=c.device_id AND i.status NOT IN ('approved','rejected')
    LEFT JOIN LATERAL (
      SELECT count(*) AS n,
        avg(value) FILTER (WHERE measured_at>=now()-interval '5 minutes') AS recent,
        avg(value) FILTER (WHERE measured_at<now()-interval '5 minutes') AS older
      FROM (SELECT value,measured_at FROM quan_ly_thiet_bi.telemetry x
        WHERE x.tenant_id=c.tenant_id AND x.device_id=c.device_id
          AND x.measured_at>=now()-interval '10 minutes' AND x.measured_at<=now()
        ORDER BY measured_at DESC LIMIT 600) v
    ) s ON true
    WHERE c.tenant_id=p_tenant AND c.enabled AND public.tenant_has_module(t.id,'quan-ly-thiet-bi')
  ), signals AS (
    SELECT *, coalesce(fresh AND value>=threshold,false) AS exceeded,
      coalesce(fresh AND n>=6 AND recent>older AND threshold>normal_value
        AND recent+(recent-older)>=threshold,false) AS rising
    FROM base
  )
  SELECT s.device_id,s.label,s.incident_id,
    least(100, (CASE WHEN exceeded THEN 55 ELSE 0 END)+(CASE WHEN offline THEN 45 ELSE 0 END)
      +(CASE WHEN rising THEN 25 ELSE 0 END)+(CASE WHEN incident_id IS NOT NULL THEN 15 ELSE 0 END)
      +(CASE WHEN created_at<now()-interval '30 minutes' THEN 10 ELSE 0 END))::int,
    concat_ws('; ',CASE WHEN exceeded THEN 'Vượt ngưỡng' END,CASE WHEN offline THEN 'Mất kết nối' END,
      CASE WHEN rising THEN 'Xu hướng tăng có thể chạm ngưỡng' END,CASE WHEN incident_id IS NOT NULL THEN 'Có sự cố đang mở' END,
      CASE WHEN NOT coalesce(fresh,false) AND NOT offline THEN 'Thiếu dữ liệu mới' END),
    n,CASE WHEN fresh AND n>=6 THEN recent-older END
  FROM signals s ORDER BY 4 DESC,s.device_id
$$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.risk_rows(uuid) FROM PUBLIC;

CREATE OR REPLACE FUNCTION api.iot_risk_priority(p_tenant text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE scope text:=public.analysis_scope(p_tenant);
BEGIN
  IF scope IS NULL THEN RAISE EXCEPTION 'Choose one organization' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.tenants t WHERE t.code=scope AND t.status='active'
    AND public.tenant_has_module(t.id,'quan-ly-thiet-bi')) THEN
    RAISE EXCEPTION 'Module not enabled' USING ERRCODE='42501';
  END IF;
  RETURN (SELECT jsonb_build_object('generated_at',now(),'scope',scope,'method','Rule-based priority, not failure probability',
    'devices',coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.score DESC,r.device_id),'[]'::jsonb))
    FROM quan_ly_thiet_bi.risk_rows((SELECT id FROM public.tenants WHERE code=scope)) r);
END $$;
REVOKE ALL ON FUNCTION api.iot_risk_priority(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_risk_priority(text) TO "commune-app";

-- Existing core agent scheduler invokes detection with trusted organization context.
CREATE OR REPLACE FUNCTION api.iot_agent_risk(p_tenant text) RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
  SELECT coalesce(json_agg(json_build_object('ref',coalesce(r.incident_id,'IOT:'||r.device_id),
    'title','Ưu tiên kiểm tra thiết bị '||r.device_id,'reason',r.reason||' (điểm '||r.score||'/100)',
    'params',json_build_object('p_ref',coalesce(r.incident_id,'IOT:'||r.device_id)))
    ORDER BY r.score DESC,r.device_id),'[]'::json)
  FROM (SELECT * FROM quan_ly_thiet_bi.risk_rows((SELECT id FROM public.tenants WHERE code=p_tenant)) WHERE score>=45 LIMIT 20) r
$$;
REVOKE ALL ON FUNCTION api.iot_agent_risk(text) FROM PUBLIC;
NOTIFY pgrst, 'reload schema';
-- Recheck current risk and tenant when a human approves; never act on stale AI parameters.
CREATE OR REPLACE FUNCTION api.iot_agent_risk_notify(p_ref text) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE scope text:=public.require_leader(); r record;
BEGIN
  PERFORM public.require_module('quan-ly-thiet-bi');
  SELECT * INTO r FROM quan_ly_thiet_bi.risk_rows((SELECT id FROM public.tenants WHERE code=scope)) x
  WHERE coalesce(x.incident_id,'IOT:'||x.device_id)=p_ref AND x.score>=45;
  IF NOT FOUND THEN RAISE EXCEPTION 'Risk no longer present' USING ERRCODE='PT409'; END IF;
  RETURN api.notification_send('Kiểm tra thiết bị '||r.device_id,r.reason,p_ref,'staff',NULL,'quan-ly-thiet-bi','nhac-viec');
END $$;
REVOKE ALL ON FUNCTION api.iot_agent_risk_notify(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.iot_agent_risk_notify(text) TO "commune-app";
COMMENT ON FUNCTION api.iot_risk_priority(text) IS 'Điểm ưu tiên thiết bị theo quy tắc, không phải xác suất hỏng; chỉ quản trị hoặc lãnh đạo đúng đơn vị đã bật gói.';
NOTIFY pgrst, 'reload schema';
