-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Public dataset: allowlist only; no account, tenant or application data.
CREATE OR REPLACE FUNCTION api.public_open_catalog() RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
  SELECT json_build_object('schema_version', '1.0.0', 'source', 'CommuneOS published procedure catalog',
    'generated_at', statement_timestamp(), 'license', NULL::text,
    'items', coalesce(json_agg(json_build_object('code', p.id, 'title', p.title, 'category', p.category,
      'version', p.version, 'sla_days', p.sla_days, 'updated_at', p.updated_at,
      'documents', (SELECT coalesce(json_agg(json_build_object('code', d.document_code, 'name', d.document_name,
        'required', d.is_required) ORDER BY d.document_code), '[]'::json)
        FROM procedure_documents d WHERE d.procedure_id = p.id)) ORDER BY p.id), '[]'::json))
  FROM procedures p WHERE p.published
$$;
REVOKE ALL ON FUNCTION api.public_open_catalog() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.public_open_catalog() TO web_anon, "citizen-app", "commune-app";
NOTIFY pgrst, 'reload schema';
