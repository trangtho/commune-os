-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
CREATE OR REPLACE FUNCTION public.xa_on_equipment_incident(p_event uuid, p_tenant uuid, p_payload jsonb) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_code text;
BEGIN
  SELECT code INTO v_code FROM tenants WHERE id=p_tenant AND status='active' AND public.tenant_has_module(id,'xa');
  IF v_code IS NULL THEN RETURN; END IF;
  IF coalesce(p_payload->>'incident_id','') !~ '^QLTB-[0-9]{8}-[0-9A-F]{6}$' THEN
    RAISE EXCEPTION 'Invalid incident event' USING ERRCODE='22023';
  END IF;
  INSERT INTO core_notifications(id,tenant_code,module,category,recipient_role,title,body)
  VALUES(p_event,v_code,'xa','itot','leader','Thiết bị phát sinh sự cố',
    'Đề nghị xem mục Thiết bị, mã sự cố ' || (p_payload->>'incident_id')) ON CONFLICT (id) DO NOTHING;
  PERFORM pg_notify('core_notifications',v_code);
END $$;
REVOKE ALL ON FUNCTION public.xa_on_equipment_incident(uuid,uuid,jsonb) FROM PUBLIC,web_anon,"commune-app";
