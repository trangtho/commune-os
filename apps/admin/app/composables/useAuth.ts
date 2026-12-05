// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import type { MessageKey } from '~/locales/vi'
type AdminInfo = { authenticated: boolean; username: string; isSysAdmin: boolean }
// Mã lỗi đăng nhập do server/api/dang-nhap.post.ts gửi trong data.code (khớp khóa login.error.* của app/locales).
const LOGIN_ERRORS = [
  'missing_credentials',
  'otp_format',
  'not_admin',
  'setup_required',
  'disabled',
  'invalid_credentials',
  'idp_unavailable',
  'idp_misconfigured',
]
const empty = (): AdminInfo => ({ authenticated: false, username: '', isSysAdmin: false })
export function useAuth() {
  const { t } = useLang()
  const info = useState<AdminInfo>('admin-session', empty)
  const username = computed(() => info.value.username)
  const isSysAdmin = computed(() => info.value.isSysAdmin)
  const isLoggedIn = computed(() => info.value.authenticated)
  async function check() {
    try {
      info.value = await $fetch<AdminInfo>('/api/auth/me', { credentials: 'same-origin' })
    } catch (error: any) {
      const status = error?.statusCode ?? error?.response?.status
      if (status === 401 || status === 403) info.value = empty()
      else
        throw createError({
          statusCode: 503,
          statusMessage: 'Chưa kiểm tra được phiên đăng nhập, vui lòng tải lại trang',
        })
    }
  }
  async function login(user: string, password: string, otp = ''): Promise<string | null> {
    try {
      info.value = await $fetch<AdminInfo>('/api/dang-nhap', {
        method: 'POST',
        body: { username: user, password, otp },
      })
      return info.value.authenticated && info.value.isSysAdmin ? null : t('login.error.not_admin')
    } catch (e: any) {
      const code = String(e?.data?.data?.code || '')
      if (LOGIN_ERRORS.includes(code)) return t(`login.error.${code}` as MessageKey)
      return e?.data?.statusMessage || e?.statusMessage || t('login.error.generic')
    }
  }
  async function logout() {
    await $fetch('/api/auth/logout', { method: 'POST' })
    info.value = empty()
    return navigateTo('/dang-nhap')
  }
  return { username, isSysAdmin, isLoggedIn, check, login, logout }
}
