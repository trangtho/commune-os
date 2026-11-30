-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Ký số mốc của sổ ghi nhận (PKI). Chuỗi băm (05-so-ghi-nhan.sql) phát hiện việc sửa một dòng, nhưng người có quyền
-- quản trị cơ sở dữ liệu vẫn có thể viết lại cả chuỗi và tính lại mọi mã băm. Dịch vụ điều phối định kỳ ký đầu chuỗi
-- của từng đơn vị bằng khóa Ed25519 nằm NGOÀI cơ sở dữ liệu (volume riêng của dịch vụ điều phối): viết lại chuỗi thì
-- mốc đã ký không còn khớp, mà không có khóa thì không ký lại được.
-- Thông điệp ký: "communeos-ledger-v1|<mã đơn vị>|<seq>|<hash>|<thời điểm ký ISO 8601 UTC>".
-- Kiểm tra: GET /workflow/ledger/signatures (dịch vụ điều phối kiểm chữ ký bằng khóa của chính nó, đối chiếu với chuỗi).
-- Chạy lại nhiều lần không lỗi.

CREATE TABLE IF NOT EXISTS ledger_checkpoints (
  id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id uuid NOT NULL REFERENCES tenants(id),
  seq       bigint NOT NULL,
  hash      text NOT NULL CHECK (hash ~ '^[0-9a-f]{64}$'),
  message   text NOT NULL CHECK (length(message) <= 300),
  key_id    text NOT NULL CHECK (key_id ~ '^[0-9a-f]{16}$'),
  signature text NOT NULL CHECK (length(signature) BETWEEN 80 AND 100),
  signed_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, seq, key_id)
);
CREATE INDEX IF NOT EXISTS ledger_checkpoints_tenant_idx ON ledger_checkpoints (tenant_id, id DESC);
-- Mốc đã ký cũng không được sửa, xóa (dùng chung hàm chặn của sổ ghi nhận).
DROP TRIGGER IF EXISTS ledger_checkpoints_no_update ON ledger_checkpoints;
CREATE TRIGGER ledger_checkpoints_no_update BEFORE UPDATE OR DELETE ON ledger_checkpoints
  FOR EACH ROW EXECUTE FUNCTION public.ledger_block_change();
DROP TRIGGER IF EXISTS ledger_checkpoints_no_truncate ON ledger_checkpoints;
CREATE TRIGGER ledger_checkpoints_no_truncate BEFORE TRUNCATE ON ledger_checkpoints
  FOR EACH STATEMENT EXECUTE FUNCTION public.ledger_block_change();
REVOKE ALL ON ledger_checkpoints FROM PUBLIC;

-- Mốc đã ký kèm mã băm hiện tại của dòng sổ tại seq đó (NULL nếu dòng đã mất). Quản trị thấy mọi đơn vị, người của
-- đơn vị chỉ thấy đơn vị mình (như api.ledger).
CREATE OR REPLACE VIEW api.ledger_checkpoints AS
SELECT c.id, t.code AS tenant_code, c.seq, c.hash, c.message, c.key_id, c.signature, c.signed_at,
       (SELECT l.hash FROM ledger_entries l WHERE l.tenant_id = c.tenant_id AND l.seq = c.seq) AS current_hash
FROM ledger_checkpoints c JOIN tenants t ON t.id = c.tenant_id
WHERE public.is_sys_admin() OR t.code = public.current_tenant_code();

-- Đầu chuỗi của từng đơn vị chưa được ký bằng khóa p_key_id (dịch vụ điều phối gọi, kèm X-Workflow-Token).
CREATE OR REPLACE FUNCTION api.system_ledger_heads(p_key_id text) RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  RETURN (SELECT coalesce(json_agg(json_build_object('tenant_code', t.code, 'seq', h.seq, 'hash', h.hash) ORDER BY t.code), '[]'::json)
          FROM tenants t
          JOIN LATERAL (SELECT l.seq, l.hash FROM ledger_entries l WHERE l.tenant_id = t.id ORDER BY l.seq DESC LIMIT 1) h ON true
          WHERE NOT EXISTS (SELECT 1 FROM ledger_checkpoints c
                             WHERE c.tenant_id = t.id AND c.seq = h.seq AND c.key_id = p_key_id));
END $$;

CREATE OR REPLACE FUNCTION api.system_ledger_checkpoint_store(
  p_tenant text, p_seq bigint, p_hash text, p_message text, p_key_id text, p_signature text
) RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_tenant uuid;
BEGIN
  IF NOT public.is_workflow_call() THEN RAISE EXCEPTION 'Chỉ dịch vụ của lõi được gọi hàm này' USING ERRCODE = 'PT403'; END IF;
  SELECT id INTO v_tenant FROM tenants WHERE code = p_tenant;
  IF v_tenant IS NULL OR NOT EXISTS (SELECT 1 FROM ledger_entries WHERE tenant_id = v_tenant AND seq = p_seq AND hash = p_hash) THEN
    RAISE EXCEPTION 'Mốc ký không khớp sổ ghi nhận' USING ERRCODE = '22023';
  END IF;
  IF p_message NOT LIKE format('communeos-ledger-v1|%s|%s|%s|%%', p_tenant, p_seq, p_hash) THEN
    RAISE EXCEPTION 'Thông điệp ký không đúng định dạng' USING ERRCODE = '22023';
  END IF;
  INSERT INTO ledger_checkpoints (tenant_id, seq, hash, message, key_id, signature)
  VALUES (v_tenant, p_seq, p_hash, p_message, p_key_id, p_signature)
  ON CONFLICT (tenant_id, seq, key_id) DO NOTHING;
  RETURN json_build_object('stored', FOUND);
END $$;

COMMENT ON VIEW api.ledger_checkpoints IS
  'Sổ ghi nhận: mốc đầu chuỗi đã ký số Ed25519 (khóa nằm ngoài cơ sở dữ liệu) kèm mã băm hiện tại tại seq đó.';
COMMENT ON FUNCTION api.system_ledger_heads(text) IS 'Sổ ghi nhận: đầu chuỗi chưa ký (dịch vụ điều phối, cần X-Workflow-Token).';
COMMENT ON FUNCTION api.system_ledger_checkpoint_store(text, bigint, text, text, text, text) IS
  'Sổ ghi nhận: lưu mốc đã ký (dịch vụ điều phối, cần X-Workflow-Token).';

REVOKE ALL ON FUNCTION api.system_ledger_heads(text),
  api.system_ledger_checkpoint_store(text, bigint, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.system_ledger_heads(text),
  api.system_ledger_checkpoint_store(text, bigint, text, text, text, text) TO web_anon;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT SELECT ON ledger_checkpoints TO "commune-app";
    GRANT SELECT ON ledger_entries TO "commune-app";
    GRANT SELECT ON api.ledger_checkpoints TO "commune-app";
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
