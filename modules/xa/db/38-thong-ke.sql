-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Gói nghiệp vụ xã: biểu đồ riêng trên Trung tâm điều hành (mục "stats" của module.json). Số liệu chung (hồ sơ mới,
-- đã xong theo ngày, trạng thái, quá hạn, thời gian xử lý) do lõi tính: api.ops_summary (core/db/init/12-dieu-hanh.sql).
-- Mỗi hàm nhận p_days (số ngày gần nhất), trả [{ "label": "...", "value": số }], chạy bằng quyền người gọi trên
-- api.dossiers nên RLS của gói quyết định thấy gì: cán bộ chỉ thấy hồ sơ của xã mình.
-- Chạy lại nhiều lần không lỗi.

-- Đầu khoảng thời gian thống kê theo múi giờ của lõi.
CREATE OR REPLACE FUNCTION public.xa_stats_since(p_days int) RETURNS timestamptz
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT ((now() AT TIME ZONE public.ops_timezone())::date - (least(greatest(coalesce(p_days, 30), 1), 366) - 1))::timestamp
         AT TIME ZONE public.ops_timezone()
$$;

-- Hồ sơ nộp trong kỳ, theo lĩnh vực.
CREATE OR REPLACE FUNCTION api.xa_stats_by_category(p_days int DEFAULT 30) RETURNS json
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce(json_agg(json_build_object('label', label, 'value', n) ORDER BY n DESC, label), '[]'::json)
  FROM (SELECT coalesce(nullif(btrim(d.category), ''), 'Khác') AS label, count(*) AS n
        FROM api.dossiers d WHERE d.submitted_at >= public.xa_stats_since(p_days) GROUP BY 1) x
$$;

-- Tám thủ tục có nhiều hồ sơ nhất trong kỳ.
CREATE OR REPLACE FUNCTION api.xa_stats_top_procedures(p_days int DEFAULT 30) RETURNS json
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce(json_agg(json_build_object('label', label, 'value', n) ORDER BY n DESC, label), '[]'::json)
  FROM (SELECT d.procedure_title AS label, count(*) AS n
        FROM api.dossiers d WHERE d.submitted_at >= public.xa_stats_since(p_days)
        GROUP BY 1 ORDER BY 2 DESC, 1 LIMIT 8) x
$$;

-- Tỷ lệ hồ sơ nộp trong kỳ phải bổ sung giấy tờ (đã có bước "supplement" trong sổ ghi nhận), theo lĩnh vực (%).
-- Lĩnh vực có tỷ lệ cao là nơi hướng dẫn thủ tục chưa rõ.
CREATE OR REPLACE FUNCTION api.xa_stats_supplement_rate(p_days int DEFAULT 30) RETURNS json
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce(json_agg(json_build_object('label', label, 'value', rate) ORDER BY rate DESC, label), '[]'::json)
  FROM (SELECT coalesce(nullif(btrim(d.category), ''), 'Khác') AS label,
               round(100.0 * count(*) FILTER (WHERE EXISTS (
                 SELECT 1 FROM api.ledger l WHERE l.ref_id = d.id AND l.action = 'supplement')) / count(*), 1) AS rate
        FROM api.dossiers d WHERE d.submitted_at >= public.xa_stats_since(p_days) GROUP BY 1) x
$$;

-- Hồ sơ đang quá hạn (mọi thời điểm nộp), theo lĩnh vực: việc cần ưu tiên ngay.
CREATE OR REPLACE FUNCTION api.xa_stats_overdue_by_category(p_days int DEFAULT 30) RETURNS json
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce(json_agg(json_build_object('label', label, 'value', n) ORDER BY n DESC, label), '[]'::json)
  FROM (SELECT coalesce(nullif(btrim(d.category), ''), 'Khác') AS label, count(*) AS n
        FROM api.dossiers d WHERE d.overdue GROUP BY 1) x
$$;

COMMENT ON FUNCTION api.xa_stats_by_category(int) IS
  'Trung tâm điều hành (gói xã): hồ sơ nộp trong p_days ngày gần nhất theo lĩnh vực. Trả [{label, value}].';
COMMENT ON FUNCTION api.xa_stats_top_procedures(int) IS
  'Trung tâm điều hành (gói xã): tám thủ tục nhiều hồ sơ nhất trong p_days ngày gần nhất. Trả [{label, value}].';
COMMENT ON FUNCTION api.xa_stats_supplement_rate(int) IS
  'Trung tâm điều hành (gói xã): tỷ lệ % hồ sơ phải bổ sung theo lĩnh vực trong p_days ngày gần nhất. Trả [{label, value}].';
COMMENT ON FUNCTION api.xa_stats_overdue_by_category(int) IS
  'Trung tâm điều hành (gói xã): hồ sơ đang quá hạn theo lĩnh vực. Trả [{label, value}].';

REVOKE ALL ON FUNCTION public.xa_stats_since(int), api.xa_stats_by_category(int), api.xa_stats_top_procedures(int),
  api.xa_stats_supplement_rate(int), api.xa_stats_overdue_by_category(int) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT EXECUTE ON FUNCTION public.xa_stats_since(int), api.xa_stats_by_category(int),
      api.xa_stats_top_procedures(int), api.xa_stats_supplement_rate(int), api.xa_stats_overdue_by_category(int)
      TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
