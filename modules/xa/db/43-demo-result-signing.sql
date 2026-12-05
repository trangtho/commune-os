-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Context minimal for the optional demo PAdES provider; never return personal documents or applicant details.
CREATE OR REPLACE FUNCTION api.demo_result_issue_context(p_id text) RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_code text := public.require_module('xa'); v_result json;
BEGIN
  IF NOT public.has_role('leader') THEN RAISE EXCEPTION 'Chỉ lãnh đạo được phát hành kết quả' USING ERRCODE='42501'; END IF;
  SELECT json_build_object('id',a.id,'tenant_code',t.code,'title',p.title,'completed_at',a.updated_at)
  INTO v_result FROM applications a JOIN tenants t ON t.id=coalesce(a.receiving_tenant_id,a.tenant_id)
  JOIN procedures p ON p.id=a.procedure_id WHERE a.id=p_id AND t.code=v_code AND a.status='completed';
  IF v_result IS NULL THEN RAISE EXCEPTION 'Không có hồ sơ hoàn thành của đơn vị này' USING ERRCODE='PT404'; END IF;
  RETURN v_result;
END $$;
REVOKE ALL ON FUNCTION api.demo_result_issue_context(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.demo_result_issue_context(text) TO "commune-app";
NOTIFY pgrst, 'reload schema';
