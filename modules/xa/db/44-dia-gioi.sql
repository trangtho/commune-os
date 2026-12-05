-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
-- Dữ liệu tham chiếu toàn quốc, không phải danh sách tenant. Mỗi snapshot bất biến theo mã băm.
BEGIN;
CREATE SCHEMA IF NOT EXISTS dia_gioi;
REVOKE ALL ON SCHEMA dia_gioi FROM PUBLIC;
CREATE TABLE IF NOT EXISTS dia_gioi.datasets (
  id text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{64}$'),
  built date NOT NULL, law_date date NOT NULL, metadata jsonb NOT NULL,
  imported_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS dia_gioi.active_dataset (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  dataset_id text NOT NULL REFERENCES dia_gioi.datasets(id)
);
CREATE TABLE IF NOT EXISTS dia_gioi.provinces (
  dataset_id text NOT NULL REFERENCES dia_gioi.datasets(id),
  ma_tinh text NOT NULL CHECK (ma_tinh ~ '^[0-9]{2}$'),
  ten text NOT NULL, ten_day_du text NOT NULL, loai text NOT NULL,
  so_don_vi_cap_xa integer NOT NULL CHECK (so_don_vi_cap_xa > 0), url text NOT NULL,
  PRIMARY KEY (dataset_id, ma_tinh)
);
CREATE TABLE IF NOT EXISTS dia_gioi.wards (
  dataset_id text NOT NULL,
  ma_xa text NOT NULL CHECK (ma_xa ~ '^[0-9]{5}$'),
  ten text NOT NULL, loai text NOT NULL, ma_tinh text NOT NULL, ten_tinh text NOT NULL,
  ma_buu_chinh text NOT NULL CHECK (ma_buu_chinh ~ '^[0-9]{5}$'),
  dien_tich_km2 numeric CHECK (dien_tich_km2 >= 0),
  quy_mo_dan_so bigint CHECK (quy_mo_dan_so >= 0), nghi_quyet text NOT NULL, url text NOT NULL,
  PRIMARY KEY (dataset_id, ma_xa),
  FOREIGN KEY (dataset_id, ma_tinh) REFERENCES dia_gioi.provinces(dataset_id, ma_tinh)
);
CREATE INDEX IF NOT EXISTS dia_gioi_wards_province ON dia_gioi.wards(dataset_id, ma_tinh, ma_xa);
CREATE INDEX IF NOT EXISTS dia_gioi_wards_postal ON dia_gioi.wards(dataset_id, ma_buu_chinh);
CREATE TABLE IF NOT EXISTS dia_gioi.legacy (
  dataset_id text NOT NULL, row_no integer NOT NULL,
  ma_xa_cu text CHECK (ma_xa_cu ~ '^[0-9]{5}$'), ten_xa_cu text NOT NULL,
  quan_huyen_cu text, tinh_cu text, ma_xa_moi text NOT NULL, ten_xa_moi text NOT NULL,
  ma_tinh text NOT NULL, ten_tinh text NOT NULL, pham_vi text NOT NULL, ten_danh_muc_cu text,
  PRIMARY KEY (dataset_id, row_no),
  FOREIGN KEY (dataset_id, ma_xa_moi) REFERENCES dia_gioi.wards(dataset_id, ma_xa)
);
CREATE INDEX IF NOT EXISTS dia_gioi_legacy_code ON dia_gioi.legacy(dataset_id, ma_xa_cu);
-- Liên kết tự nguyện; không tạo tenant, không sửa Keycloak/RLS, không đổi nơi nhận hồ sơ.
CREATE TABLE IF NOT EXISTS dia_gioi.tenant_links (
  tenant_id uuid PRIMARY KEY REFERENCES public.tenants(id) ON DELETE CASCADE,
  dataset_id text NOT NULL, ma_xa text NOT NULL,
  linked_at timestamptz NOT NULL DEFAULT now(), linked_by text NOT NULL,
  FOREIGN KEY (dataset_id, ma_xa) REFERENCES dia_gioi.wards(dataset_id, ma_xa)
);
REVOKE ALL ON ALL TABLES IN SCHEMA dia_gioi FROM PUBLIC;
COMMIT;
