// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Gói nghiệp vụ, qua API lõi:
//   GET  /rest/modules                 gói đã cài (COMMUNEOS_MODULES)
//   GET  /rest/tenant_modules          gói bật cho từng đơn vị
//   POST /rest/rpc/set_tenant_module   bật / tắt một gói cho một đơn vị (tắt không xóa dữ liệu của gói)
import type { Module, TenantModule } from '~/types'

export function useModules() {
  const { api } = useApi()
  const { t } = useLang()
  const { tm } = useCoreI18n()
  const raw = useState<Module[]>('modules', () => [])
  // Tên gói, tên loại đơn vị theo ngôn ngữ đang chọn (bản dịch của gói ở lõi; thiếu thì chữ gốc).
  const modules = computed<Module[]>(() =>
    raw.value.map((m) => ({
      ...m,
      title: tm(m.name, 'title', m.title),
      kind_title: m.kind_title ? tm(m.name, 'tenantKind.title', m.kind_title) : m.kind_title,
    })),
  )
  const tenantModules = useState<TenantModule[]>('tenant-modules', () => [])
  const error = ref<string | null>(null)

  async function load() {
    error.value = null
    try {
      ;[raw.value, tenantModules.value] = await Promise.all([
        api<Module[]>('/modules'),
        api<TenantModule[]>('/tenant_modules'),
      ])
    } catch (e) {
      error.value = (e as Error).message
    }
  }

  const has = (code: string, module: string) =>
    tenantModules.value.some((m) => m.tenant_code === code && m.module === module)
  const modulesOf = (code: string) => tenantModules.value.filter((m) => m.tenant_code === code)
  /** Gói xã có được cài trên lõi không (để hiện phần thủ tục, hồ sơ). */
  const xaInstalled = computed(() => modules.value.some((m) => m.name === 'xa'))
  /** Loại đơn vị do các gói đã cài định nghĩa (xã, doanh nghiệp...). */
  const kinds = computed(() =>
    modules.value
      .filter((m) => m.kind_code)
      .map((m) => ({ code: m.kind_code as string, title: m.kind_title || (m.kind_code as string) })),
  )
  const kindTitle = (kind: string | null | undefined) =>
    kinds.value.find((k) => k.code === kind)?.title ?? t('common.unclassified')
  /** Gói dùng được cho một loại đơn vị: gói không giới hạn loại, hoặc có loại này trong danh sách. */
  const modulesForKind = (kind: string | null | undefined) =>
    modules.value.filter((m) => !m.tenant_kinds?.length || (!!kind && m.tenant_kinds.includes(kind)))

  async function setModule(code: string, module: string, enabled: boolean): Promise<string | null> {
    try {
      await api('/rpc/set_tenant_module', { method: 'POST', body: { tenant_code: code, module, enabled } })
      await load()
      return null
    } catch (e) {
      return (e as Error).message
    }
  }

  return {
    modules,
    tenantModules,
    error,
    load,
    has,
    modulesOf,
    xaInstalled,
    setModule,
    kinds,
    kindTitle,
    modulesForKind,
  }
}
