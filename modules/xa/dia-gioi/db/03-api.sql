-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
BEGIN;

-- Chuyển quyền khai báo RPC từ gói địa giới cũ trước khi db-setup đồng bộ gói xa.
UPDATE public.core_public_rpc SET module = 'xa'
WHERE module = 'dia-gioi-hanh-chinh' AND name IN (
  'administrative_dataset_info',
  'administrative_provinces',
  'administrative_wards',
  'administrative_resolve_address'
);
-- Explicit Vietnamese folding, no extra PostgreSQL extension or locale dependency.
CREATE OR REPLACE FUNCTION dia_gioi.fold(p_value text) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT trim(regexp_replace(translate(lower(coalesce(p_value,'')),
    'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ',
    'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'), '\s+', ' ', 'g'))
$$;
CREATE OR REPLACE FUNCTION dia_gioi.version(p_version text DEFAULT NULL) RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.core_modules WHERE name='xa') THEN
    RAISE EXCEPTION 'Administrative dataset module is not installed' USING ERRCODE='PT404';
  END IF;
  SELECT dataset_id INTO v FROM dia_gioi.active_dataset WHERE singleton;
  v := coalesce(p_version,v);
  IF v IS NULL OR NOT EXISTS (SELECT 1 FROM dia_gioi.datasets WHERE id=v) THEN
    RAISE EXCEPTION 'Unknown administrative dataset' USING ERRCODE='22023';
  END IF;
  RETURN v;
END $$;
CREATE OR REPLACE FUNCTION dia_gioi.info(p_version text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT jsonb_build_object('dataset_id',id,'built',built,'law_date',law_date,
    'source','Địa Chỉ Việt (diachiviet.com)','source_url','https://diachiviet.com/du-lieu-mo/',
    'license','CC-BY-4.0','legacy_attribution','Thang Le Quoc (MIT): https://github.com/thanglequoc/vietnamese-provinces-database',
    'reference_only',true,'counts',metadata->'files') FROM dia_gioi.datasets WHERE id=p_version
$$;
CREATE OR REPLACE FUNCTION api.administrative_dataset_info(p_version text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text := dia_gioi.version(p_version);
BEGIN
  RETURN dia_gioi.info(v) || jsonb_build_object(
    'versions',(SELECT jsonb_agg(jsonb_build_object('dataset_id',id,'built',built,'law_date',law_date) ORDER BY built DESC,id) FROM dia_gioi.datasets),
    'ward_types',(SELECT jsonb_object_agg(loai,n) FROM (SELECT loai,count(*) n FROM dia_gioi.wards WHERE dataset_id=v GROUP BY loai) x),
    'legacy_missing_code',(SELECT count(*) FROM dia_gioi.legacy WHERE dataset_id=v AND ma_xa_cu IS NULL),
    'legacy_split_codes',(SELECT count(*) FROM (SELECT ma_xa_cu FROM dia_gioi.legacy WHERE dataset_id=v AND ma_xa_cu IS NOT NULL GROUP BY ma_xa_cu HAVING count(DISTINCT ma_xa_moi)>1) x));
END $$;
CREATE OR REPLACE FUNCTION api.administrative_provinces(p_version text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text := dia_gioi.version(p_version);
BEGIN
  RETURN jsonb_build_object('dataset',dia_gioi.info(v),'items',coalesce((SELECT jsonb_agg(to_jsonb(p)-'dataset_id' ORDER BY ma_tinh) FROM dia_gioi.provinces p WHERE dataset_id=v),'[]'::jsonb));
END $$;
CREATE OR REPLACE FUNCTION api.administrative_wards(p_province text DEFAULT NULL,p_query text DEFAULT NULL,
  p_limit integer DEFAULT 30,p_offset integer DEFAULT 0,p_version text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text := dia_gioi.version(p_version); q text := dia_gioi.fold(p_query);
BEGIN
  IF length(coalesce(p_query,''))>120 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100
     OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000
     OR (p_province IS NOT NULL AND p_province !~ '^[0-9]{2}$') THEN
    RAISE EXCEPTION 'Invalid lookup filters' USING ERRCODE='22023';
  END IF;
  RETURN (WITH matches AS MATERIALIZED (
    SELECT w.* FROM dia_gioi.wards w WHERE dataset_id=v AND (p_province IS NULL OR ma_tinh=p_province)
    AND (q='' OR CASE WHEN q ~ '^[0-9]{5}$' THEN ma_xa=q OR ma_buu_chinh=q
      ELSE strpos(dia_gioi.fold(ten || ' ' || ten_tinh || ' ' || ma_xa || ' ' || ma_buu_chinh),q)>0 END)
  ), page AS (SELECT * FROM matches ORDER BY ma_xa LIMIT p_limit OFFSET p_offset)
  SELECT jsonb_build_object('dataset',dia_gioi.info(v),'total',(SELECT count(*) FROM matches),'offset',p_offset,'limit',p_limit,
    'items',coalesce((SELECT jsonb_agg(to_jsonb(page)-'dataset_id' ORDER BY ma_xa) FROM page),'[]'::jsonb)));
END $$;
-- Exact old code or exact folded old name (including alternate name). No inferred address or automatic assignment.
CREATE OR REPLACE FUNCTION api.administrative_resolve_address(p_old_code text DEFAULT NULL,p_old_name text DEFAULT NULL,
  p_old_district text DEFAULT NULL,p_old_province text DEFAULT NULL,p_version text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text := dia_gioi.version(p_version); n text := dia_gioi.fold(p_old_name);
BEGIN
  IF (p_old_code IS NULL AND n IN ('','-')) OR (p_old_code IS NOT NULL AND p_old_code !~ '^[0-9]{5}$')
     OR greatest(length(coalesce(p_old_name,'')),length(coalesce(p_old_district,'')),length(coalesce(p_old_province,'')))>120 THEN
    RAISE EXCEPTION 'Provide an old code or exact old name' USING ERRCODE='22023';
  END IF;
  RETURN (WITH matches AS MATERIALIZED (
    SELECT l.* FROM dia_gioi.legacy l WHERE dataset_id=v
    AND (p_old_code IS NULL OR ma_xa_cu=p_old_code)
    AND (n='' OR dia_gioi.fold(ten_xa_cu)=n OR dia_gioi.fold(ten_danh_muc_cu)=n)
    AND (dia_gioi.fold(p_old_district)='' OR dia_gioi.fold(quan_huyen_cu)=dia_gioi.fold(p_old_district))
    AND (dia_gioi.fold(p_old_province)='' OR dia_gioi.fold(tinh_cu)=dia_gioi.fold(p_old_province))
  ), summary AS (SELECT count(DISTINCT ma_xa_moi) n,count(*) rows_n,
    coalesce(bool_or(pham_vi<>'toàn bộ' OR ma_xa_cu IS NULL),false) partial FROM matches),
  grouped AS (SELECT m.ma_xa_moi,jsonb_agg(to_jsonb(m)-'dataset_id'-'row_no' ORDER BY m.row_no) evidence
    FROM matches m GROUP BY m.ma_xa_moi ORDER BY m.ma_xa_moi LIMIT 100),
  candidates AS (SELECT w.ma_xa, (to_jsonb(w)-'dataset_id') || jsonb_build_object('evidence',g.evidence) item
    FROM grouped g JOIN dia_gioi.wards w ON w.dataset_id=v AND w.ma_xa=g.ma_xa_moi)
  SELECT jsonb_build_object('dataset',dia_gioi.info(v),'candidate_count',s.n,'matched_rows',s.rows_n,'truncated',s.n>100,
    'status',CASE WHEN s.n=0 THEN 'not_found' WHEN s.n>1 THEN 'ambiguous' WHEN s.partial THEN 'review_required' ELSE 'single_candidate' END,
    'requires_confirmation',true,'items',coalesce((SELECT jsonb_agg(item ORDER BY ma_xa) FROM candidates),'[]'::jsonb)) FROM summary s);
END $$;
-- Only system administrators can inspect or write links. No public route discloses tenant data.
CREATE OR REPLACE FUNCTION dia_gioi.require_admin() RETURNS void
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT public.is_sys_admin() OR public.current_staff_id() IS NULL THEN
    RAISE EXCEPTION 'System administrator required' USING ERRCODE='42501';
  END IF;
END $$;
CREATE OR REPLACE FUNCTION api.administrative_tenant_links() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text := dia_gioi.version(NULL);
BEGIN
  PERFORM dia_gioi.require_admin();
  RETURN jsonb_build_object('dataset',dia_gioi.info(v),'items',coalesce((SELECT jsonb_agg(jsonb_build_object(
    'tenant_code',t.code,'tenant_name',t.name,'status',t.status,'ma_xa',l.ma_xa,'ward_name',w.ten,'province_name',w.ten_tinh,
    'dataset_id',l.dataset_id,'stale',coalesce(l.dataset_id<>v,false),'linked_at',l.linked_at) ORDER BY t.code)
    FROM public.tenants t LEFT JOIN dia_gioi.tenant_links l ON l.tenant_id=t.id
    LEFT JOIN dia_gioi.wards w ON w.dataset_id=l.dataset_id AND w.ma_xa=l.ma_xa),'[]'::jsonb));
END $$;
CREATE OR REPLACE FUNCTION api.administrative_link_tenant(p_tenant text,p_ward text,p_version text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v text; t uuid; previous dia_gioi.tenant_links;
BEGIN
  PERFORM dia_gioi.require_admin();
  PERFORM dia_gioi.version(NULL);
  SELECT dataset_id INTO v FROM dia_gioi.active_dataset WHERE singleton FOR SHARE;
  IF p_version IS DISTINCT FROM v THEN RAISE EXCEPTION 'Dataset changed; reload and confirm' USING ERRCODE='PT409'; END IF;
  SELECT id INTO t FROM public.tenants WHERE code=p_tenant AND status='active' FOR UPDATE;
  IF t IS NULL THEN RAISE EXCEPTION 'Active organization not found' USING ERRCODE='22023'; END IF;
  SELECT * INTO previous FROM dia_gioi.tenant_links WHERE tenant_id=t;
  IF p_ward IS NULL THEN
    DELETE FROM dia_gioi.tenant_links WHERE tenant_id=t;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM dia_gioi.wards WHERE dataset_id=v AND ma_xa=p_ward) THEN
      RAISE EXCEPTION 'Unknown ward code' USING ERRCODE='22023';
    END IF;
    INSERT INTO dia_gioi.tenant_links(tenant_id,dataset_id,ma_xa,linked_by) VALUES(t,v,p_ward,public.current_staff_id())
      ON CONFLICT(tenant_id) DO UPDATE SET dataset_id=excluded.dataset_id,ma_xa=excluded.ma_xa,linked_at=now(),linked_by=excluded.linked_by;
  END IF;
  IF previous.ma_xa IS DISTINCT FROM p_ward OR (p_ward IS NOT NULL AND previous.dataset_id IS DISTINCT FROM v) THEN
    PERFORM public.ledger_record(t,'administrative-location','administrative_link',public.current_staff_id(),
      jsonb_build_object('old',previous.ma_xa,'new',p_ward,'version',v)::text,now());
  END IF;
  RETURN jsonb_build_object('tenant_code',p_tenant,'ma_xa',p_ward,'dataset_id',v);
END $$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA dia_gioi FROM PUBLIC;
REVOKE ALL ON FUNCTION api.administrative_dataset_info(text),api.administrative_provinces(text),
  api.administrative_wards(text,text,integer,integer,text),api.administrative_resolve_address(text,text,text,text,text),
  api.administrative_tenant_links(),api.administrative_link_tenant(text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.administrative_dataset_info(text),api.administrative_provinces(text),
  api.administrative_wards(text,text,integer,integer,text),api.administrative_resolve_address(text,text,text,text,text) TO web_anon,"commune-app";
GRANT EXECUTE ON FUNCTION api.administrative_tenant_links(),api.administrative_link_tenant(text,text,text) TO "commune-app";
COMMENT ON FUNCTION api.administrative_wards(text,text,integer,integer,text) IS 'Public reference data: province, search by ward name/code/postal code, bounded pagination, version pinning.';
COMMENT ON FUNCTION api.administrative_resolve_address(text,text,text,text,text) IS 'Old-to-new candidates with source scope. Always requires human confirmation.';
COMMENT ON FUNCTION api.administrative_link_tenant(text,text,text) IS 'System admin only: record a reference link for an existing active organization; does not change intake routing.';
COMMIT;
