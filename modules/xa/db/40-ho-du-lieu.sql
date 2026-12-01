-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Tập dữ liệu của gói xã cho hồ dữ liệu của lõi (mục "lake" trong module.json, core/db/init/17-ho-du-lieu.sql):
-- các bước của hồ sơ theo thủ tục và lĩnh vực. Không đưa dữ liệu cá nhân (tên, điện thoại, nội dung kê khai, ghi chú,
-- người xử lý) xuống hồ dữ liệu. Chạy lại nhiều lần không lỗi.
CREATE OR REPLACE VIEW lake.xa_ho_so_su_kien AS
SELECT a.tenant_id, e.created_at AS ts, e.id AS event_id, a.id AS application_id, a.procedure_id,
       p.category AS linh_vuc, e.event_type
FROM application_events e
JOIN applications a ON a.id = e.application_id
JOIN procedures p ON p.id = a.procedure_id
WHERE a.status <> 'draft';
