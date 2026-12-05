// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Nơi duy nhất lấy và sửa dữ liệu đơn vị (xã, công ty...), qua API lõi:
//   GET  /rest/tenants                 danh sách đơn vị
//   POST /accounts/tenants             thêm đơn vị, bật gói, tạo tài khoản lãnh đạo (trả mật khẩu tạm một lần)
//   POST /rest/rpc/set_tenant_status   khóa / mở khóa
import type { IssuedPassword, Tenant } from '~/types'

export interface NewTenantForm {
  code: string
  name: string
  leaderUsername: string
  leaderFullName: string
  leaderEmail: string
  /** Loại đơn vị (xa, doanh-nghiep...), quyết định gói nào bật được. */
  kind: string
  /** Gói nghiệp vụ bật cho đơn vị, ví dụ ["xa"]. */
  modules: string[]
}

const CODE_PATTERN = /^[a-z0-9]+(-[a-z0-9]+)*$/
export const USERNAME_PATTERN = /^[a-z0-9][a-z0-9._-]{2,49}$/

export function useTenants() {
  const { api } = useApi()
  const { t } = useLang()
  const tenants = useState<Tenant[]>('tenants', () => [])
  const loading = ref(false)
  const loadError = ref<string | null>(null)

  async function load() {
    loading.value = true
    loadError.value = null
    try {
      tenants.value = await api<Tenant[]>('/tenants')
    } catch (e) {
      loadError.value = (e as Error).message
    } finally {
      loading.value = false
    }
  }

  /** Kiểm tra nhanh trên trình duyệt; máy chủ vẫn kiểm tra lại. */
  function validate(form: NewTenantForm): string | null {
    const code = form.code.trim()
    if (!code) return t('error.tenantCode')
    if (!CODE_PATTERN.test(code)) {
      return t('error.tenantCodeFormat')
    }
    if (tenants.value.some((x) => x.code === code)) return t('error.tenantExists', { code })
    if (!form.name.trim()) return t('error.tenantName')
    if (!USERNAME_PATTERN.test(form.leaderUsername.trim().toLowerCase())) {
      return t('error.leaderUsername')
    }
    if (!form.leaderFullName.trim()) return t('error.leaderName')
    return null
  }

  /** Tạo đơn vị, bật gói và tạo tài khoản lãnh đạo trong một lần gọi. Lỗi thì lõi hủy đơn vị vừa tạo. */
  async function addTenant(form: NewTenantForm): Promise<{ error: string | null; leader?: IssuedPassword }> {
    const error = validate(form)
    if (error) return { error }
    try {
      const r = await api<{ leader: IssuedPassword }>('/accounts/tenants', {
        method: 'POST',
        body: {
          code: form.code.trim(),
          name: form.name.trim(),
          kind: form.kind || undefined,
          modules: form.modules,
          leaderUsername: form.leaderUsername.trim().toLowerCase(),
          leaderFullName: form.leaderFullName.trim(),
          leaderEmail: form.leaderEmail.trim() || undefined,
        },
      })
      await load()
      return { error: null, leader: r.leader }
    } catch (e) {
      return { error: (e as Error).message }
    }
  }

  async function toggleLock(tenant: Tenant): Promise<string | null> {
    const status = tenant.status === 'active' ? 'locked' : 'active'
    try {
      await api('/rpc/set_tenant_status', { method: 'POST', body: { code: tenant.code, status } })
      await load()
      return null
    } catch (e) {
      return (e as Error).message
    }
  }

  return { tenants, loading, loadError, load, addTenant, toggleLock }
}
