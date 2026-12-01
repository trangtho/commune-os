// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Trung tâm điều hành: số liệu chung của lõi (POST /rest/rpc/ops_summary) và biểu đồ riêng của các gói đơn vị đang
// dùng (POST /rest/rpc/ops_widgets, rồi gọi từng hàm gói khai báo). Mọi lời gọi bằng token của cán bộ, lõi tự lọc theo
// đơn vị (RLS); trình duyệt không gọi thẳng lõi. Một biểu đồ lỗi không làm hỏng cả trang.
import { coreRpc } from '../utils/core-api'

const PERIODS = [7, 30, 90] as const
type Widget = { module: string; rpc: string; title: string; chart: string; unit: string }
type Item = { label: string; value: number }

// Chỉ nhận đúng dạng [{ label, value }] từ hàm của gói, tối đa 12 mục.
function items(raw: unknown): Item[] {
  if (!Array.isArray(raw)) return []
  return raw
    .filter((x): x is { label: unknown; value: unknown } => !!x && typeof x === 'object')
    .map((x) => ({ label: String(x.label ?? '').slice(0, 120), value: Number(x.value) }))
    .filter((x) => x.label && Number.isFinite(x.value))
    .slice(0, 12)
}

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const asked = Number(getQuery(event).days)
  const days = (PERIODS as readonly number[]).includes(asked) ? asked : 30
  const [summary, widgets] = await Promise.all([
    coreRpc<Record<string, unknown>>(event, 'ops_summary', { p_days: days }),
    coreRpc<Widget[]>(event, 'ops_widgets', {}),
  ])
  const results = await Promise.allSettled((widgets || []).map((w) => coreRpc<unknown>(event, w.rpc, { p_days: days })))
  return {
    days,
    summary,
    widgets: (widgets || []).map((w, i) => {
      const r = results[i]
      return {
        module: w.module,
        rpc: w.rpc,
        title: w.title,
        chart: w.chart,
        unit: w.unit || '',
        items: r.status === 'fulfilled' ? items(r.value) : [],
        error: r.status === 'rejected' ? 'Không tải được biểu đồ này' : null,
      }
    }),
  }
})
