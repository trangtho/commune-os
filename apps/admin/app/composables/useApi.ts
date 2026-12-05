// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Một chỗ duy nhất gọi API lõi: tự gắn token, tự đổi lỗi kỹ thuật thành câu dễ hiểu.
// Ví dụ: const xa = await api<Tenant[]>("/tenants")                    → /rest/tenants (API dữ liệu)
//        await api("/accounts/tenants", { method: "POST", body })     → dịch vụ tài khoản của lõi
//        await api("/workflow/ledger/signatures")                      → dịch vụ điều phối của lõi
type Options = { method?: 'GET' | 'POST' | 'PATCH'; body?: Record<string, unknown> }

export class ApiError extends Error {}

export function useApi() {
  const { logout } = useAuth()
  const { t } = useLang()

  async function api<T>(path: string, options: Options = {}): Promise<T> {
    try {
      return await $fetch<T>(`/api/core${/^\/(accounts|workflow)\//.test(path) ? path : `/rest${path}`}`, {
        method: options.method ?? 'GET',
        body: options.body,
      })
    } catch (e: any) {
      const status = e?.response?.status
      const message: string | undefined = e?.data?.data?.message ?? e?.data?.message
      if (status === 401) {
        await logout()
        throw new ApiError(t('error.session'))
      }
      if (status === 409) throw new ApiError(message ?? t('error.conflict'))
      if (status === 403) throw new ApiError(message ?? t('error.forbidden'))
      if (status === 400) throw new ApiError(message ?? t('error.invalid'))
      if (status === 404) throw new ApiError(message ?? t('error.notFound'))
      if (status === 422 || status === 502 || status === 503) throw new ApiError(message ?? t('error.rejected'))
      throw new ApiError(t('error.network'))
    }
  }

  return { api }
}
