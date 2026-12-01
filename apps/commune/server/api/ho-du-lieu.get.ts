// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Lịch sử dài hạn từ hồ dữ liệu của lõi (GET /lake/datasets, GET /lake/<tập>/daily qua cổng APISIX), bằng token của
// cán bộ: lõi chỉ trả phân vùng của đơn vị mình. Phân tích chạy bằng DuckDB trên tệp Parquet, không tải cơ sở dữ liệu
// nghiệp vụ. Hồ dữ liệu chưa sẵn sàng thì trả available: false, trang Báo cáo vẫn hiện phần còn lại.
import { requireStaff, signOut } from '../utils/session'

type Dataset = {
  name: string
  title: string
  module: string
  dimension: string | null
  partitions: number
  rows: number
  first_day: string
  last_day: string
}
type Daily = {
  dataset: string
  from: string
  to: string
  partitions: number
  rows: number
  verified_sha256: number
  daily: { day: string; rows: number }[]
  by_dimension: { value: string; rows: number }[]
  dimension?: string
}

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const actor = await requireStaff(event)
  const { gatewayUrl } = useRuntimeConfig(event)
  const get = <T>(path: string) =>
    $fetch<T>(`${gatewayUrl}/lake${path}`, {
      headers: { Authorization: `Bearer ${actor.token}` },
      timeout: 20000,
      retry: 0,
    })
  try {
    const { datasets } = await get<{ datasets: Dataset[] }>('/datasets')
    // Tập của gói (nếu có) cho chiều phân tích theo nghiệp vụ; không có thì dùng sổ ghi nhận của lõi.
    const main = datasets.find((d) => d.module !== 'core') || datasets[0]
    const to = new Date(Date.now() + 7 * 3600_000 - 86400_000).toISOString().slice(0, 10)
    const from = new Date(Date.now() + 7 * 3600_000 - 365 * 86400_000).toISOString().slice(0, 10)
    const analysis = main ? await get<Daily>(`/${encodeURIComponent(main.name)}/daily?from=${from}&to=${to}`) : null
    return { available: true, datasets, analysis, title: main?.title ?? null }
  } catch (e: any) {
    if (e?.response?.status === 401) {
      signOut(event)
      throw createError({ statusCode: 401, statusMessage: 'Phiên đăng nhập đã hết, vui lòng đăng nhập lại' })
    }
    return { available: false, datasets: [], analysis: null, title: null }
  }
})
