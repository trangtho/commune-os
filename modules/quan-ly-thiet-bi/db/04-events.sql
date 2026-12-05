-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
CREATE OR REPLACE FUNCTION quan_ly_thiet_bi.publish_incident_opened() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.device_id IS NOT NULL THEN
    PERFORM public.event_publish('quan-ly-thiet-bi',NEW.tenant_id,'equipment.incident.opened',NEW.id,
      jsonb_build_object('incident_id',NEW.id));
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION quan_ly_thiet_bi.publish_incident_opened() FROM PUBLIC;
DROP TRIGGER IF EXISTS publish_incident_opened ON quan_ly_thiet_bi.items;
CREATE TRIGGER publish_incident_opened AFTER INSERT ON quan_ly_thiet_bi.items
FOR EACH ROW EXECUTE FUNCTION quan_ly_thiet_bi.publish_incident_opened();
