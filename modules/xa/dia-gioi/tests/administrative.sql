-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Run after db-setup, in an isolated demo database. No committed fixture data.
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.core_modules WHERE name='xa') OR
     EXISTS (SELECT 1 FROM public.core_modules WHERE name='dia-gioi-hanh-chinh') THEN
    RAISE EXCEPTION 'Administrative data must belong to xa only';
  END IF;
  IF (SELECT count(*) FROM public.core_public_rpc WHERE module='xa' AND name IN (
    'administrative_dataset_info','administrative_provinces','administrative_wards','administrative_resolve_address')) <> 4 THEN
    RAISE EXCEPTION 'Public RPC ownership';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.core_catalogs WHERE module='xa' AND name='dia-gioi' AND page='/don-vi-hanh-chinh') THEN
    RAISE EXCEPTION 'Administrative catalog registration';
  END IF;
END $$;
SET LOCAL ROLE web_anon;
DO $$
DECLARE d jsonb; r jsonb; v text;
BEGIN
  d := api.administrative_dataset_info(); v := d->>'dataset_id';
  IF (d->'counts'->'tinh'->>'rows')::int <> 34 OR (d->'counts'->'xa'->>'rows')::int <> 3321
     OR (d->'counts'->'xa-cu-moi'->>'rows')::int <> 10618 THEN RAISE EXCEPTION 'Snapshot counts'; END IF;
  IF (d->>'legacy_missing_code')::int<>32 OR (d->>'legacy_split_codes')::int<>463 THEN RAISE EXCEPTION 'Legacy counts'; END IF;
  IF jsonb_array_length(api.administrative_provinces(v)->'items')<>34 THEN RAISE EXCEPTION 'Province list'; END IF;
  r := api.administrative_wards('01','00004',30,0,v);
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'ma_xa'='00004') THEN RAISE EXCEPTION 'Leading zero'; END IF;
  r := api.administrative_wards('01','11120',30,0,v);
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'ma_xa'='00004') THEN RAISE EXCEPTION 'Postal code'; END IF;
  r := api.administrative_wards('01','Phuong Ba Dinh',30,0,v);
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'ma_xa'='00004') THEN RAISE EXCEPTION 'Accent folding'; END IF;
  r := api.administrative_resolve_address('00007',NULL,NULL,NULL,v);
  IF r->>'status'<>'ambiguous' OR (r->>'candidate_count')::int<>2 OR r->>'requires_confirmation'<>'true'
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'ma_xa'='00008')
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'ma_xa'='00025') THEN RAISE EXCEPTION 'Split mapping'; END IF;
  r := api.administrative_resolve_address(NULL,'Phuong Cong Vi','Quan Ba Dinh','Ha Noi',v);
  IF (r->>'candidate_count')::int<>2 THEN RAISE EXCEPTION 'Legacy name'; END IF;
  BEGIN
    PERFORM api.administrative_wards(NULL,NULL,101,0,v);
    RAISE EXCEPTION 'Unbounded page accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
  IF has_function_privilege('web_anon','api.administrative_tenant_links()','EXECUTE') OR
     has_function_privilege('web_anon','api.administrative_link_tenant(text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'Public tenant grant'; END IF;
END $$;
RESET ROLE;
INSERT INTO public.tenants(id,code,name,status) VALUES ('7ca256fc-6e79-42e4-abd7-e69838eea932','administrative-sql-test','Administrative test','active');
SET LOCAL ROLE "commune-app";
SELECT set_config('request.jwt.claims','{"sub":"administrative-test","tenant_id":"administrative-sql-test","realm_access":{"roles":["leader"]}}',true);
DO $$ BEGIN
  BEGIN
    PERFORM api.administrative_tenant_links(); RAISE EXCEPTION 'Leader read accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM api.administrative_link_tenant('administrative-sql-test','00004',api.administrative_dataset_info()->>'dataset_id');
    RAISE EXCEPTION 'Leader write accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SELECT set_config('request.jwt.claims','{"sub":"administrative-test","realm_access":{"roles":["sys_admin"]}}',true);
DO $$ DECLARE v text := api.administrative_dataset_info()->>'dataset_id'; r jsonb;
BEGIN
  BEGIN
    PERFORM api.administrative_link_tenant('administrative-sql-test','00004',repeat('0',64));
    RAISE EXCEPTION 'Stale version accepted';
  EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL; END;
  PERFORM api.administrative_link_tenant('administrative-sql-test','00004',v);
  r := api.administrative_tenant_links();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'tenant_code'='administrative-sql-test' AND x->>'ma_xa'='00004') THEN RAISE EXCEPTION 'Link missing'; END IF;
  PERFORM api.administrative_link_tenant('administrative-sql-test',NULL,v);
  r := api.administrative_tenant_links();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(r->'items') x WHERE x->>'tenant_code'='administrative-sql-test' AND x->>'ma_xa' IS NULL) THEN RAISE EXCEPTION 'Unlink failed'; END IF;
END $$;
RESET ROLE;
DO $$ BEGIN
  IF (SELECT count(*) FROM public.ledger_entries WHERE tenant_id='7ca256fc-6e79-42e4-abd7-e69838eea932' AND action='administrative_link')<>2 THEN RAISE EXCEPTION 'Missing audit trail'; END IF;
  RAISE NOTICE 'Administrative dataset, ambiguity, permissions, version checks and tenant links passed';
END $$;
ROLLBACK;
