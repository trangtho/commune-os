// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Bản dịch của các gói lấy từ dịch vụ bản địa hóa của lõi (api.i18n_bundle, core/db/init/18-ban-dia-hoa.sql).
// Bảng quản trị không giữ chữ của gói nào: tên gói, loại đơn vị, danh mục, tác tử, tên thao tác trong sổ ghi nhận...
// đều tra theo khóa gói khai báo (core/sdk/module-sdk.mjs, i18nKeys); thiếu bản dịch thì hiện chữ gốc tiếng Việt.
// Giao diện của chính bảng quản trị dịch bằng useLang (app/locales).
interface Bundle {
  lang: string
  default: string
  locales: { code: string; title: string }[]
  modules: Record<string, Record<string, string>>
}

export function useCoreI18n() {
  const { api } = useApi()
  const { lang } = useLang()
  const bundles = useState<Record<string, Bundle>>('core-i18n', () => ({}))
  const bundle = computed(() => bundles.value[lang.value])

  async function load() {
    const l = lang.value
    if (bundles.value[l]) return
    try {
      const b = await api<Bundle>('/rpc/i18n_bundle', { method: 'POST', body: { p_lang: l } })
      bundles.value = { ...bundles.value, [l]: b }
    } catch {
      // Lõi chưa có dịch vụ bản dịch hoặc mất kết nối: hiện chữ gốc.
    }
  }

  // Chữ của gói theo ngôn ngữ đang chọn: tm('doanh-nghiep', 'catalogs.loai-don.title', 'Loại đơn nghỉ phép').
  function tm(module: string, key: string, source: string): string {
    return bundle.value?.modules?.[module]?.[key] ?? source
  }

  // Tên thao tác trong sổ ghi nhận: dòng sổ không ghi gói, nên tra lõi trước rồi các gói; không có thì hiện mã.
  function ledgerAction(action: string): string {
    const modules = bundle.value?.modules ?? {}
    const key = `ledger.${action}`
    if (modules.core?.[key]) return modules.core[key]!
    for (const m of Object.keys(modules).sort()) if (modules[m]?.[key]) return modules[m]![key]!
    return action
  }

  return { bundle, load, tm, ledgerAction }
}
