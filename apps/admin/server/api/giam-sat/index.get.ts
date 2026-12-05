// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { adminSession } from '../../utils/session'
// Explicit expected targets, not the count of whatever samples happen to exist.
const services = [
  ['API Gateway', 'http://gateway:9080/public/rpc/public_platform'],
  ['Identity', 'http://identity:9000/health/ready'],
  ['Workflow', 'http://orchestrator:3000/health'],
  ['Accounts', 'http://accounts:3000/health'],
  ['Files', 'http://files:3000/health'],
  ['Lake', 'http://lake:3000/health'],
  ['Storage', 'http://storage:8333/healthz'],
] as const
// Chưa bật giám sát thì tên máy "prometheus" không tồn tại: mỗi lần tra tên có thể treo vài giây và chiếm luồng DNS của
// Node, làm các lời gọi lõi khác (gateway) quá hạn kết nối. Vì vậy thử bằng một truy vấn trước, không có thì nhớ
// trạng thái "chưa bật" trong 60 giây thay vì gửi cả loạt truy vấn mỗi lần trang tự làm mới.
const UNAVAILABLE_FOR_MS = 60_000
let unavailableUntil = 0
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  await adminSession.token(event)
  const { monitoringUrl } = useRuntimeConfig(event)
  if (!monitoringUrl) return { enabled: false, values: {}, services: [] }
  type Sample = { metric?: Record<string, string>; value: [number, string] }
  async function query(expression: string): Promise<Sample[] | null> {
    try {
      const data = await $fetch<{ status?: string; data?: { result?: Sample[] } }>(`${monitoringUrl}/api/v1/query`, {
        query: { query: expression },
        timeout: 3500,
        retry: 0,
        redirect: 'error',
      })
      return data.status === 'success' && Array.isArray(data.data?.result) ? data.data.result : null
    } catch {
      return null
    }
  }
  if (Date.now() < unavailableUntil)
    return { enabled: false, state: 'unavailable', values: {}, services: [], alerts: null }
  if ((await query('vector(1)')) === null) {
    unavailableUntil = Date.now() + UNAVAILABLE_FOR_MS
    return { enabled: false, state: 'unavailable', values: {}, services: [], alerts: null }
  }
  unavailableUntil = 0
  // Check actual source timestamp, not the timestamp of an instant query evaluation.
  const probes =
    'probe_success{job="core-probe"} and on(job,instance) (up{job="core-probe"} == 1) and on(job,instance) (time()-timestamp(probe_success{job="core-probe"}) < 60)'
  const queries = {
    cpu: '100 * (1 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m])))',
    ram: '100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)',
    requests: 'sum(rate(apisix_http_status[5m]))',
    latency: 'histogram_quantile(0.95,sum by(le)(rate(apisix_http_latency_bucket{type="request"}[5m])))',
    hot: 'communeos_iot_hot_rows and on(job,instance) up == 1',
    cold: 'communeos_iot_cold_rows and on(job,instance) up == 1',
    alerts: 'sum(ALERTS{alertstate="firing"}) or vector(0)',
  }
  const [samples, entries, alertSamples] = await Promise.all([
    query(probes),
    Promise.all(
      Object.entries(queries).map(async ([key, expression]) => {
        const result = await query(expression)
        const raw = result?.length === 1 ? Number(result[0].value[1]) : NaN
        return [key, Number.isFinite(raw) ? raw : null] as const
      }),
    ),
    query('ALERTS{alertstate="firing"}'),
  ])
  if (samples === null && alertSamples === null && entries.every(([, value]) => value === null)) {
    return { enabled: false, state: 'unavailable', values: {}, services: [], alerts: null }
  }
  const detail = services.map(([name, target]) => {
    const sample = samples?.find((s) => s.metric?.instance === target)
    return { name, state: sample?.value[1] === '1' ? 'healthy' : sample?.value[1] === '0' ? 'unhealthy' : 'unknown' }
  })
  const values: Record<string, number | null> = Object.fromEntries(entries)
  values.total = detail.length
  values.collected = detail.filter((s) => s.state !== 'unknown').length
  values.up = values.collected === 0 ? null : detail.filter((s) => s.state === 'healthy').length
  const state = values.collected === 0 ? 'unknown' : values.collected < detail.length ? 'partial' : 'available'
  // Only expose known low-cardinality labels, not arbitrary annotations or URLs.
  const alerts =
    alertSamples?.slice(0, 50).map((s) => ({
      name: s.metric?.alertname || 'Unknown',
      severity: s.metric?.severity || 'unknown',
      job: s.metric?.job || '',
    })) ?? null
  return { enabled: true, state, values, services: detail, alerts, checkedAt: new Date().toISOString() }
})
