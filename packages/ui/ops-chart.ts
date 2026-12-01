// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Tính toán cho biểu đồ của Trung tâm điều hành (không phụ thuộc Vue, kiểm thử được bằng node --test).
// Bản gốc ở packages/ui/ops-chart.ts; packages/sync-shared.mjs chép sang apps/commune/utils và apps/admin/app/utils.

export interface DailyPoint {
  day: string
  new: number
  finished: number
  events?: number
}
export interface TrendPoint {
  x: number
  yNew: number
  yFinished: number
  day: string
  new: number
  finished: number
}
export interface Trend {
  width: number
  height: number
  plot: { left: number; right: number; top: number; bottom: number }
  points: TrendPoint[]
  newLine: string
  newArea: string
  finishedLine: string
  ticks: { y: number; value: number }[]
  labels: { x: number; text: string }[]
}

// Giá trị lớn nhất "đẹp" (1, 2, 5 × 10^k) không nhỏ hơn n, cùng các vạch chia đều (tối đa 5 khoảng).
export function niceScale(n: number): { max: number; ticks: number[] } {
  const value = Math.max(1, Math.ceil(Number.isFinite(n) ? n : 0))
  const exp = Math.pow(10, Math.floor(Math.log10(value)))
  const max = [1, 2, 5, 10].map((m) => m * exp).find((m) => m >= value) ?? 10 * exp
  const step = max <= 5 ? 1 : max / 5
  const ticks: number[] = []
  for (let t = 0; t <= max + 1e-9; t += step) ticks.push(Math.round(t * 100) / 100)
  return { max, ticks }
}

// "2026-11-28" → "28/11".
export function formatDay(iso: string): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(iso || '')
  return m ? `${m[3]}/${m[2]}` : String(iso || '')
}

export function formatNumber(n: number | null | undefined, digits = 0): string {
  if (n === null || n === undefined || !Number.isFinite(Number(n))) return '—'
  return Number(n).toLocaleString('vi-VN', { maximumFractionDigits: digits, minimumFractionDigits: 0 })
}

// Số giờ → "45 phút", "5 giờ", "3,5 ngày".
export function formatDuration(hours: number | null | undefined): string {
  if (hours === null || hours === undefined || !Number.isFinite(Number(hours)) || Number(hours) < 0) return '—'
  const h = Number(hours)
  if (h < 1) return `${Math.max(1, Math.round(h * 60))} phút`
  if (h < 24) return `${formatNumber(h, h < 10 ? 1 : 0)} giờ`
  return `${formatNumber(h / 24, 1)} ngày`
}

// Tên trạng thái hiển thị; trạng thái lạ (gói khác khai báo) giữ nguyên mã.
const STATUS: Record<string, string> = {
  draft: 'Bản nháp',
  submitted: 'Mới gửi, chờ xử lý',
  processing: 'Đang xử lý',
  supplement: 'Chờ bổ sung',
  completed: 'Hoàn thành',
  rejected: 'Không đồng ý',
  approved: 'Đã duyệt',
  dept_approved: 'Chờ duyệt bước cuối',
}
export function statusLabel(status: string): string {
  return STATUS[status] ?? status
}

// Độ dài thanh (0–100) theo giá trị lớn nhất; đơn vị "%" thì so với 100.
export function barPercents(values: number[], unit = ''): number[] {
  const max = unit === '%' ? 100 : Math.max(0, ...values.map((v) => (Number.isFinite(v) ? v : 0)))
  return values.map((v) => (max > 0 && Number.isFinite(v) ? Math.min(100, Math.max(0, (v / max) * 100)) : 0))
}

// Tọa độ SVG cho biểu đồ hai đường: đối tượng mới (có vùng tô) và đã xong theo ngày.
export function buildTrend(daily: DailyPoint[], width = 720, height = 240): Trend {
  const plot = { left: 36, right: width - 12, top: 12, bottom: height - 28 }
  const rows = Array.isArray(daily) ? daily : []
  const { max, ticks } = niceScale(Math.max(0, ...rows.map((d) => Math.max(d.new || 0, d.finished || 0))))
  const span = plot.right - plot.left
  const x = (i: number) => (rows.length <= 1 ? plot.left + span / 2 : plot.left + (span * i) / (rows.length - 1))
  const y = (v: number) => plot.bottom - ((plot.bottom - plot.top) * (v || 0)) / max
  const r = (n: number) => Math.round(n * 10) / 10
  const points = rows.map((d, i) => ({
    x: r(x(i)),
    yNew: r(y(d.new)),
    yFinished: r(y(d.finished)),
    day: d.day,
    new: d.new || 0,
    finished: d.finished || 0,
  }))
  const line = (key: 'yNew' | 'yFinished') => points.map((p, i) => `${i ? 'L' : 'M'}${p.x} ${p[key]}`).join(' ')
  const newLine = line('yNew')
  const newArea = points.length
    ? `${newLine} L${points[points.length - 1].x} ${plot.bottom} L${points[0].x} ${plot.bottom} Z`
    : ''
  // Nhãn trục ngày theo bề rộng (khoảng 80px một nhãn), luôn có ngày cuối; hai nhãn cách nhau ít nhất 48px.
  const every = Math.max(1, Math.ceil(rows.length / Math.max(2, Math.floor(span / 80))))
  const labels: { x: number; text: string }[] = []
  points.forEach((p, i) => {
    if (i % every !== 0 && i !== points.length - 1) return
    if (i === points.length - 1) while (labels.length && p.x - labels[labels.length - 1].x < 48) labels.pop()
    else if (labels.length && p.x - labels[labels.length - 1].x < 48) return
    labels.push({ x: p.x, text: formatDay(p.day) })
  })
  return {
    width,
    height,
    plot,
    points,
    newLine,
    newArea,
    finishedLine: line('yFinished'),
    ticks: ticks.map((v) => ({ y: r(y(v)), value: v })),
    labels,
  }
}
