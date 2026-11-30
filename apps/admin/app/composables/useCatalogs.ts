// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Danh mục cấu hình do các gói khai báo (mục "catalogs" của module.json; core/db/init/16-danh-muc.sql).
// Bảng quản trị dựng trang "Gói nghiệp vụ", trang danh mục và tab trong trang chi tiết đơn vị từ đây.
//   GET /rest/catalogs   danh mục của các gói đang cài
export interface CatalogField {
  name: string;
  label: string;
  type?: "text" | "textarea" | "number" | "boolean";
  required?: boolean;
}
export interface Catalog {
  module: string;
  module_title: string;
  kind_title: string | null;
  tenant_kinds: string[];
  name: string;
  title: string;
  description: string;
  view: string | null;
  key: string;
  fields: CatalogField[];
  save: string | null;
  tenant_toggle: string | null;
  page: string | null;
}

export function useCatalogs() {
  const { api } = useApi();
  const catalogs = useState<Catalog[]>("catalogs", () => []);

  async function load() {
    try {
      catalogs.value = await api<Catalog[]>("/catalogs");
    } catch {
      catalogs.value = [];
    }
  }

  /** Đường dẫn của danh mục: trang riêng của gói, hoặc trang dựng sẵn. */
  const linkOf = (c: Catalog) => c.page ?? `/danh-muc/${c.module}/${c.name}`;
  return { catalogs, load, linkOf };
}
