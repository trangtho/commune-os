// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Danh mục cấu hình do các gói khai báo (mục "catalogs" của module.json; core/db/init/16-danh-muc.sql).
// Bảng quản trị dựng trang "Gói nghiệp vụ", trang danh mục và tab trong trang chi tiết đơn vị từ đây.
//   GET /rest/catalogs   danh mục của các gói đang cài
export interface CatalogField {
  name: string
  label: string
  type?: 'text' | 'textarea' | 'number' | 'boolean'
  required?: boolean
}
export interface Catalog {
  module: string
  module_title: string
  kind_title: string | null
  tenant_kinds: string[]
  name: string
  title: string
  description: string
  view: string | null
  key: string
  fields: CatalogField[]
  save: string | null
  tenant_toggle: string | null
  page: string | null
}

export function useCatalogs() {
  const { api } = useApi()
  const { tm } = useCoreI18n()
  const raw = useState<Catalog[]>('catalogs', () => [])
  // Chữ của danh mục (tên, mô tả, nhãn cột, tên gói) theo ngôn ngữ đang chọn, khóa theo module.json của gói.
  const catalogs = computed<Catalog[]>(() =>
    raw.value.map((c) => {
      const k = `catalogs.${c.name}`
      return {
        ...c,
        module_title: tm(c.module, 'title', c.module_title),
        kind_title: c.kind_title ? tm(c.module, 'tenantKind.title', c.kind_title) : c.kind_title,
        title: tm(c.module, `${k}.title`, c.title),
        description: c.description ? tm(c.module, `${k}.description`, c.description) : c.description,
        fields: c.fields.map((f) => ({ ...f, label: tm(c.module, `${k}.fields.${f.name}.label`, f.label) })),
      }
    }),
  )

  async function load() {
    try {
      raw.value = await api<Catalog[]>('/catalogs')
    } catch {
      raw.value = []
    }
  }

  /** Đường dẫn của danh mục: trang riêng của gói, hoặc trang dựng sẵn. */
  const linkOf = (c: Catalog) => c.page ?? `/danh-muc/${c.module}/${c.name}`
  return { catalogs, load, linkOf }
}
