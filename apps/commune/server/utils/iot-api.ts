// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import type { H3Event } from 'h3'
import { coreRpc } from './core-api'
import { requireStaff, signOut } from './session'

// Kênh cán bộ thuộc gói xã. API riêng của IT/OT vẫn dùng độc lập qua APISIX.
export async function iotEnabled(event: H3Event): Promise<boolean> {
  const modules = await coreRpc<string[]>(event, 'my_modules', {})
  return Array.isArray(modules) && modules.includes('xa') && modules.includes('quan-ly-thiet-bi')
}

export async function requireIot(event: H3Event): Promise<void> {
  if (!(await iotEnabled(event))) {
    throw createError({
      statusCode: 403,
      statusMessage: 'Đơn vị phải bật gói xã và gói giám sát thiết bị để dùng màn hình này',
    })
  }
}

export async function iotRpc<T>(event: H3Event, fn: string, body: Record<string, unknown>): Promise<T> {
  await requireIot(event)
  return coreRpc<T>(event, fn, body)
}

// Cùng hợp đồng lỗi và phiên đăng nhập với coreWorkflow của Kênh cán bộ.
// Không nhận tenant, resource hoặc token từ trình duyệt; lõi quyết định quyền và trạng thái.
export async function iotWorkflow<T>(
  event: H3Event,
  id: string,
  action: string,
  note: string,
  expectedStatus: string,
): Promise<T> {
  await requireIot(event)
  const actor = await requireStaff(event)
  const { gatewayUrl } = useRuntimeConfig(event)
  try {
    return await $fetch<T>(`${gatewayUrl}/workflow/quan-ly-thiet-bi/${encodeURIComponent(id)}/actions`, {
      method: 'POST',
      body: { action, note, expectedStatus },
      headers: { Authorization: `Bearer ${actor.token}` },
      timeout: 15000,
      retry: 0,
      redirect: 'error',
    })
  } catch (e: any) {
    const status = e?.response?.status
    if (status === 401) {
      signOut(event)
      throw createError({ statusCode: 401, statusMessage: 'Phiên đăng nhập đã hết, vui lòng đăng nhập lại' })
    }
    if ([400, 403, 404, 409].includes(status)) {
      throw createError({ statusCode: status, statusMessage: e?.data?.message || 'Yêu cầu không hợp lệ' })
    }
    throw createError({
      statusCode: 502,
      statusMessage: 'Không gọi được động cơ quy trình. Kiểm tra docker compose đã chạy chưa.',
    })
  }
}
