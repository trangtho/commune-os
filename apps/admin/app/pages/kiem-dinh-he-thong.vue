<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { simulateWorkload, type WorkDay } from '~/utils/workload'

type ProcessReport = {
  generated_at: string
  from: string
  until_exclusive: string
  events: number
  completed_samples: number
  mean_cycle_hours: number | null
  daily: WorkDay[]
  transitions: { source: string; target: string; count: number; mean_hours: number; p90_hours: number }[]
}
type AgentReport = {
  pending: number
  overlapping_objects: number
  overlap_proposals: number
  by_tenant: { tenant_code: string; overlapping_objects: number; proposals: number }[]
}
type Risk = { device_id: string; label: string; score: number; reason: string; samples: number }
type Evidence = {
  schema: number
  commit: string
  dirty: boolean
  generated_at: string
  environment: { os: string; arch: string }
  checks: { id: string; status: string; duration_ms: number | null }[]
}
const { api } = useApi()
const tenants = ref<{ code: string; name: string }[]>([])
const tenant = ref('')
const process = ref<ProcessReport | null>(null)
const agents = ref<AgentReport | null>(null)
const risk = ref<Risk[] | null>(null)
const errors = ref<string[]>([])
const busy = ref(false)
const starting = ref<number | null>(null)
const people = ref<number | null>(null)
const capacity = ref<number | null>(null)
const evidence = ref<Evidence | null>(null)
const evidenceError = ref('')
const forecast = computed(() => {
  if (!process.value || starting.value === null || people.value === null || capacity.value === null) return null
  return simulateWorkload(process.value.daily, starting.value, people.value, capacity.value)
})
const alternate = computed(() => {
  if (!process.value || starting.value === null || people.value === null || capacity.value === null) return null
  return simulateWorkload(process.value.daily, starting.value, people.value + 1, capacity.value)
})
const bottlenecks = computed(() => [...(process.value?.transitions || [])].sort((a, b) => b.p90_hours - a.p90_hours))
const bottleneck = computed(() => bottlenecks.value.find((edge) => edge.count >= 5))
const fmt = (value: number | null | undefined) => value?.toLocaleString('vi-VN', { maximumFractionDigits: 2 }) ?? '—'

async function reload() {
  if (busy.value) return
  busy.value = true
  errors.value = []
  process.value = null
  agents.value = null
  risk.value = null
  const scope = tenant.value || null
  const results = await Promise.allSettled([
    api<ProcessReport>('/rpc/analysis_process', { method: 'POST', body: { p_days: 30, p_tenant: scope } }),
    api<AgentReport>('/rpc/analysis_agent_queue', { method: 'POST', body: { p_tenant: scope } }),
    scope
      ? api<{ devices: Risk[] }>('/rpc/iot_risk_priority', { method: 'POST', body: { p_tenant: scope } })
      : Promise.resolve(null),
  ])
  const [p, a, r] = results
  if (p.status === 'fulfilled') process.value = p.value
  else errors.value.push('Chưa tải được phân tích quy trình.')
  if (a.status === 'fulfilled') agents.value = a.value
  else errors.value.push('Chưa tải được hàng đợi tác tử.')
  if (r.status === 'fulfilled') risk.value = r.value?.devices ?? null
  else errors.value.push('Chưa tải được IT/OT; kiểm tra đơn vị đã bật gói thiết bị.')
  busy.value = false
}

async function importEvidence(event: Event) {
  evidence.value = null
  evidenceError.value = ''
  const file = (event.target as HTMLInputElement).files?.[0]
  if (!file) return
  try {
    if (file.size > 256000) throw new Error('Báo cáo quá lớn')
    const value = JSON.parse(await file.text()) as Evidence
    if (
      value.schema !== 1 ||
      !/^[a-f0-9]{40}$/.test(value.commit) ||
      typeof value.dirty !== 'boolean' ||
      !Number.isFinite(Date.parse(value.generated_at)) ||
      !value.environment ||
      typeof value.environment.os !== 'string' ||
      typeof value.environment.arch !== 'string' ||
      !Array.isArray(value.checks) ||
      value.checks.length > 100 ||
      !value.checks.every(
        (c) =>
          typeof c.id === 'string' &&
          c.id.length <= 100 &&
          ['passed', 'failed', 'not_run'].includes(c.status) &&
          (c.duration_ms === null || (Number.isFinite(c.duration_ms) && c.duration_ms >= 0)),
      )
    ) {
      throw new Error('Báo cáo không đúng hợp đồng')
    }
    evidence.value = value
  } catch {
    evidenceError.value = 'Không đọc được báo cáo kiểm định hợp lệ.'
  }
}

onMounted(async () => {
  try {
    tenants.value = await api<{ code: string; name: string }[]>('/tenants?select=code,name&order=code')
  } catch {
    // Global aggregate is still available when the selector fails.
  }
  await reload()
})
</script>

<template>
  <section class="space-y-5">
    <header>
      <h1 class="text-2xl font-bold text-brand-800">CommuneOS Quality Center</h1>
      <p class="mt-1 text-sm text-slate-600">Phân tích vận hành và minh chứng kiểm định / Operations and evidence</p>
      <div class="mt-3 flex flex-wrap items-end gap-3">
        <label class="block text-sm font-semibold">
          Phạm vi
          <select v-model="tenant" :disabled="busy" class="block rounded-lg border p-2" @change="reload">
            <option value="">Toàn hệ thống</option>
            <option v-for="item in tenants" :key="item.code" :value="item.code">{{ item.name }}</option>
          </select>
        </label>
        <button type="button" :disabled="busy" class="rounded-lg border px-4 py-2" @click="reload">
          {{ busy ? 'Đang tải…' : 'Làm mới' }}
        </button>
        <NuxtLink to="/tinh-trang" class="text-sm font-semibold text-brand-700">Tình trạng dịch vụ</NuxtLink>
        <NuxtLink to="/giam-sat" class="text-sm font-semibold text-brand-700">Giám sát</NuxtLink>
        <NuxtLink to="/goi-nghiep-vu" class="text-sm font-semibold text-brand-700">Module</NuxtLink>
      </div>
    </header>
    <p v-for="message in errors" :key="message" role="alert" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">
      {{ message }}
    </p>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">Phân tích quy trình thực tế</h2>
      <p class="text-sm text-slate-600">
        Số liệu từ sổ ghi nhận trong 30 ngày đã kết thúc. Các cạnh là hành động quan sát được, không phải kết luận tuân
        thủ BPMN. P90 lớn là ứng viên cần rà soát, không tự động xác định nguyên nhân chậm.
      </p>
      <template v-if="process">
        <p class="text-xs text-slate-500">{{ process.from }} – trước {{ process.until_exclusive }}</p>
        <div class="grid gap-3 sm:grid-cols-3">
          <div class="rounded-lg bg-slate-50 p-3">{{ fmt(process.events) }} sự kiện</div>
          <div class="rounded-lg bg-slate-50 p-3">{{ fmt(process.completed_samples) }} mẫu đủ đầu/cuối</div>
          <div class="rounded-lg bg-slate-50 p-3">{{ fmt(process.mean_cycle_hours) }} giờ trung bình</div>
        </div>
        <p v-if="bottleneck" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">
          Ưu tiên rà soát {{ bottleneck.source }} → {{ bottleneck.target }} (P90 {{ fmt(bottleneck.p90_hours) }} giờ,
          {{ bottleneck.count }} mẫu). Kiểm tra thời gian chờ và quy tắc phân công trước khi thay đổi quy trình.
        </p>
        <div class="overflow-x-auto">
          <table class="w-full text-left text-sm">
            <thead>
              <tr class="border-b">
                <th class="p-2">Cặp hành động</th>
                <th class="p-2">Số lần</th>
                <th class="p-2">TB (giờ)</th>
                <th class="p-2">P90 (giờ)</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="edge in bottlenecks.slice(0, 15)" :key="`${edge.source}:${edge.target}`" class="border-b">
                <td class="p-2">{{ edge.source }} → {{ edge.target }}</td>
                <td class="p-2">{{ fmt(edge.count) }}</td>
                <td class="p-2">{{ fmt(edge.mean_hours) }}</td>
                <td class="p-2">{{ fmt(edge.p90_hours) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p v-if="!bottlenecks.length" class="text-sm text-slate-500">Chưa có cặp hành động trong khoảng chọn.</p>
      </template>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">Mô phỏng tải công việc 7 ngày</h2>
      <p class="text-sm text-slate-600">
        Dùng trung bình lượt gửi trong tối đa 28 ngày lịch. Nhập lượng tồn hiện tại và năng suất giả định; không phải dự
        báo SLA hay khuyến nghị tự động điều chuyển cán bộ.
      </p>
      <div class="grid gap-3 sm:grid-cols-3">
        <label class="text-sm">
          Tồn ban đầu
          <input v-model.number="starting" type="number" min="0" class="block w-full rounded border p-2" />
        </label>
        <label class="text-sm">
          Số người xử lý
          <input v-model.number="people" type="number" min="0" step="1" class="block w-full rounded border p-2" />
        </label>
        <label class="text-sm">
          Năng suất / người / ngày
          <input v-model.number="capacity" type="number" min="0" class="block w-full rounded border p-2" />
        </label>
      </div>
      <template v-if="forecast && alternate">
        <p class="text-sm">
          Trung bình {{ fmt(forecast.average) }} lượt gửi/ngày; năng lực {{ fmt(forecast.throughput) }}. MAE lượt
          gửi/ngày (kiểm tra 7 ngày cuối): {{ fmt(forecast.backtestMae) }}.
        </p>
        <div class="overflow-x-auto">
          <table class="w-full text-left text-sm">
            <thead>
              <tr class="border-b">
                <th class="p-2">Ngày</th>
                <th class="p-2">Tồn dự kiến</th>
                <th class="p-2">Nếu thêm 1 người</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(point, i) in forecast.points" :key="point.day" class="border-b">
                <td class="p-2">{{ point.day }}</td>
                <td class="p-2">{{ fmt(point.backlog) }}</td>
                <td class="p-2">{{ fmt(alternate.points[i]?.backlog) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>
      <p v-else class="text-sm text-slate-500">Cần dữ liệu lịch sử và ba giá trị hợp lệ.</p>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">Điều phối tác tử AI</h2>
      <p class="text-sm text-slate-600">Đề xuất chồng lấn cần người duyệt kiểm tra, không tự động loại bỏ.</p>
      <p v-if="agents" class="text-sm">
        {{ fmt(agents.pending) }} đề xuất đang chờ · {{ fmt(agents.overlapping_objects) }} đối tượng có nhiều đề xuất ·
        {{ fmt(agents.overlap_proposals) }} đề xuất liên quan.
      </p>
      <ul v-if="agents?.by_tenant.length" class="space-y-1 text-sm">
        <li v-for="row in agents.by_tenant" :key="row.tenant_code">
          {{ row.tenant_code }}: {{ row.overlapping_objects }} đối tượng, {{ row.proposals }} đề xuất
        </li>
      </ul>
      <NuxtLink to="/tac-tu" class="text-sm font-semibold text-brand-700">Quản trị tác tử hiện có</NuxtLink>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">Ưu tiên thiết bị IT/OT</h2>
      <p class="text-sm text-slate-600">Điểm quy tắc 0–100, không phải xác suất hỏng thiết bị. Chọn một đơn vị.</p>
      <ul v-if="risk?.length" class="space-y-2">
        <li v-for="row in risk" :key="row.device_id" class="rounded-lg border p-3 text-sm">
          <b>{{ row.label }} ({{ row.device_id }}) — {{ row.score }}/100</b>
          <p>{{ row.reason || 'Chưa phát hiện dấu hiệu theo quy tắc' }} · {{ row.samples }} mẫu gần đây</p>
        </li>
      </ul>
      <p v-else class="text-sm text-slate-500">Chưa có danh sách thiết bị trong phạm vi.</p>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">Minh chứng kiểm thử</h2>
      <p class="text-sm text-slate-600">
        Nhập JSON do công cụ kiểm định hoặc CI tạo. Tệp chỉ được đọc tại trình duyệt; không xác thực chữ ký hay xuất xứ.
        Không có báo cáo không đồng nghĩa đã đạt.
      </p>
      <label class="block text-sm font-semibold">
        Báo cáo JSON
        <input type="file" accept=".json,application/json" class="block max-w-full" @change="importEvidence" />
      </label>
      <p v-if="evidenceError" role="alert" class="text-sm text-red-700">{{ evidenceError }}</p>
      <template v-if="evidence">
        <p class="break-all text-xs text-slate-600">Commit: {{ evidence.commit }} · {{ evidence.generated_at }}</p>
        <p class="text-sm">{{ evidence.environment.os }} / {{ evidence.environment.arch }}</p>
        <p v-if="evidence.dirty" class="text-sm text-amber-800">Mã nguồn khi chạy có thay đổi chưa commit.</p>
        <ul class="space-y-1 text-sm">
          <li v-for="(check, i) in evidence.checks" :key="i" class="flex justify-between gap-2 border-b py-1">
            <span>{{ check.id }}</span>
            <b>{{ check.status }} · {{ fmt(check.duration_ms) }} ms</b>
          </li>
        </ul>
      </template>
    </section>
  </section>
</template>
