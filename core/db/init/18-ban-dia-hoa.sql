-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
--
-- Dịch thuật và bản địa hóa dùng chung (Tầng 1): mọi gói, mọi ứng dụng lấy bản dịch từ lõi, không tự giữ từ điển của
-- gói khác. Tiếng Việt là ngôn ngữ gốc: chữ trong module.json (tên gói, danh mục, tác tử...) là bản tiếng Việt.
--   * core_locales: ngôn ngữ lõi hỗ trợ, một ngôn ngữ mặc định (vi).
--   * core_messages: bản dịch theo (gói, ngôn ngữ, khóa). Gói khai báo ở mục "i18n" của module.json
--       "i18n": { "en": "i18n/en.json", "vi": "i18n/vi.json" }
--     mỗi tệp là một đối tượng JSON phẳng { "khóa": "văn bản" }. migrate.sh nạp (i18n_sync), bản của lõi ở
--     core/db/i18n/<ngôn ngữ>.json nạp với gói "core". Khóa theo cấu trúc module.json (core/sdk/module-sdk.mjs,
--     i18nKeys): title, tenantKind.title, roles.<tên>.title, catalogs.<tên>.fields.<cột>.label, agents.<tên>.title,
--     workflows.<tên>.label, stats.<hàm>.title...; khóa tự do: ledger.<thao tác> (tên thao tác trong sổ ghi nhận),
--     status.<mã> (trạng thái), ui.<...> (giao diện riêng của gói).
--   * api.i18n_bundle(p_lang): toàn bộ bản dịch một ngôn ngữ, nhóm theo gói; ngôn ngữ chưa hỗ trợ thì trả ngôn ngữ mặc
--     định. Gọi được khi chưa đăng nhập (/public/rpc/i18n_bundle): bản dịch không phải dữ liệu mật.
--   * public.i18n_text(gói, khóa, ngôn ngữ, chữ gốc): cho SQL của lõi và gói, thiếu bản dịch thì trả chữ gốc.
-- Chạy lại nhiều lần không lỗi.

CREATE TABLE IF NOT EXISTS core_locales (
  code       text PRIMARY KEY CHECK (code ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  title      text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 40),   -- tên ngôn ngữ viết bằng chính ngôn ngữ đó
  is_default boolean NOT NULL DEFAULT false,
  position   int NOT NULL DEFAULT 0
);
CREATE UNIQUE INDEX IF NOT EXISTS core_locales_one_default ON core_locales (is_default) WHERE is_default;
REVOKE ALL ON core_locales FROM PUBLIC;
INSERT INTO core_locales (code, title, is_default, position) VALUES
  ('vi', 'Tiếng Việt', true, 1),
  ('en', 'English', false, 2)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS core_messages (
  module text NOT NULL CHECK (module ~ '^[a-z][a-z0-9-]{0,62}$'),
  lang   text NOT NULL REFERENCES core_locales (code),
  key    text NOT NULL CHECK (key ~ '^[A-Za-z0-9_.-]{1,200}$'),
  text   text NOT NULL CHECK (length(text) <= 2000),
  PRIMARY KEY (module, lang, key)
);
REVOKE ALL ON core_messages FROM PUBLIC;

-- Thay toàn bộ bản dịch một ngôn ngữ của một gói bằng nội dung tệp (khóa không còn trong tệp thì bỏ).
-- Ngôn ngữ lõi chưa hỗ trợ hoặc tệp sai dạng thì báo lỗi ngay khi cài gói.
CREATE OR REPLACE FUNCTION public.i18n_sync(p_module text, p_lang text, p_messages json) RETURNS int
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE v_count int;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM core_locales WHERE code = p_lang) THEN
    RAISE EXCEPTION 'Gói % khai báo bản dịch "%" nhưng lõi chưa hỗ trợ ngôn ngữ này (core_locales)', p_module, p_lang;
  END IF;
  IF json_typeof(p_messages) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Bản dịch "%" của gói % phải là đối tượng JSON { "khóa": "văn bản" }', p_lang, p_module;
  END IF;
  IF EXISTS (SELECT 1 FROM json_each(p_messages) e WHERE json_typeof(e.value) <> 'string') THEN
    RAISE EXCEPTION 'Bản dịch "%" của gói %: mọi giá trị phải là chuỗi', p_lang, p_module;
  END IF;
  DELETE FROM core_messages WHERE module = p_module AND lang = p_lang;
  INSERT INTO core_messages (module, lang, key, text)
  SELECT p_module, p_lang, e.key, e.value FROM json_each_text(p_messages) e;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END $$;
REVOKE ALL ON FUNCTION public.i18n_sync(text, text, json) FROM PUBLIC;

-- Gói không còn khai báo một ngôn ngữ: bỏ bản dịch ngôn ngữ đó của gói.
CREATE OR REPLACE FUNCTION public.i18n_prune(p_module text, p_langs text[]) RETURNS void
LANGUAGE sql SET search_path = public AS $$
  DELETE FROM core_messages WHERE module = p_module AND NOT (lang = ANY (coalesce(p_langs, '{}')))
$$;
REVOKE ALL ON FUNCTION public.i18n_prune(text, text[]) FROM PUBLIC;

-- Ngôn ngữ dùng cho yêu cầu: ngôn ngữ đã hỗ trợ, nếu không thì mặc định.
CREATE OR REPLACE FUNCTION public.i18n_lang(p_lang text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce((SELECT code FROM core_locales WHERE code = p_lang),
                  (SELECT code FROM core_locales WHERE is_default), 'vi')
$$;

CREATE OR REPLACE FUNCTION public.i18n_text(p_module text, p_key text, p_lang text, p_source text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce((SELECT text FROM core_messages
                   WHERE module = p_module AND key = p_key AND lang = public.i18n_lang(p_lang)), p_source)
$$;

CREATE OR REPLACE FUNCTION api.i18n_bundle(p_lang text DEFAULT NULL) RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH l AS (SELECT public.i18n_lang(p_lang) AS code)
  SELECT json_build_object(
    'lang', (SELECT code FROM l),
    'default', (SELECT code FROM core_locales WHERE is_default),
    'locales', (SELECT json_agg(json_build_object('code', code, 'title', title) ORDER BY position, code) FROM core_locales),
    'modules', coalesce((
      SELECT json_object_agg(module, messages) FROM (
        SELECT m.module, json_object_agg(m.key, m.text) AS messages
        FROM core_messages m, l WHERE m.lang = l.code
          AND (m.module = 'core' OR m.module IN (SELECT name FROM core_modules))
        GROUP BY m.module) x), '{}'::json))
$$;
REVOKE ALL ON FUNCTION api.i18n_bundle(text) FROM PUBLIC;
INSERT INTO core_public_rpc (module, name) VALUES ('core', 'i18n_bundle') ON CONFLICT (name) DO NOTHING;

DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'commune-app') THEN
    GRANT EXECUTE ON FUNCTION api.i18n_bundle(text) TO "commune-app";
  END IF;
  IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'web_anon') THEN
    GRANT EXECUTE ON FUNCTION api.i18n_bundle(text) TO web_anon;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
