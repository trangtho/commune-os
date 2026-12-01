<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<!--
Trung tâm điều hành (không gian Dữ liệu số [D]): số liệu do lõi tính từ sổ ghi nhận và trạng thái hiện tại của các
loại đối tượng có quy trình (GET /api/dieu-hanh → /rest/rpc/ops_summary), cùng biểu đồ riêng của các gói đơn vị
đang dùng. Lõi lọc theo đơn vị của cán bộ (RLS). Tự cập nhật khi có hồ sơ mới hoặc hồ sơ đổi bước (/api/live).
-->
<script setup lang="ts">
import { Activity, AlertTriangle, CheckCircle2, Clock3, Inbox, RefreshCw, Timer } from 'lucide-vue-next'
import type { DailyPoint } from '~/utils/ops-chart'
import type { Governance } from '~/components/DataGovernance.vue'

type StatusRow = { status: string; count: number; final: boolean }
type Resource = {
  module: string
  name: string
  label: string
  total: number
  open: number
  overdue: number | null
  avg_hours: number | null
  finished_in_period: number
  by_status: StatusRow[]
}
type Summary = {
  generated_at: string
  days: number
  from: string
  to: string
  scope: string
  tenant_code: string | null
  totals: { new: number; finished: number; events: number; open: number; overdue: number }
  daily: DailyPoint[]
  resources: Resource[]
  governance?: Governance
}
type Widget = {
  module: string
  rpc: string
  title: string
  unit: string
  items: { label: string; value: number }[]
  error: string | null
}

const PERIODS = [
  { days: 7, label: '7 ngày' },
  { days: 30, label: '30 ngày' },
  { days: 90, label: '90 ngày' },
]
const days = ref(30)
const { data, pending, error, refresh } = await useFetch<{ days: number; summary: Summary; widgets: Widget[] }>(
  '/api/dieu-hanh',
  {
    key: 'staff-ops',
    query: { days },
    watch: [days],
  },
)
// Có thay đổi thì plugins/live-updates tải lại ngay (sự kiện từ /api/live); đây chỉ là dự phòng khi mất kết nối.
useAutoRefresh(() => true, 60_000)

const summary = computed(() => data.value?.summary)
const totals = computed(() => summary.value?.totals ?? { new: 0, finished: 0, events: 0, open: 0, overdue: 0 })
const resources = computed(() => summary.value?.resources ?? [])
const avgHours = computed(() => {
  const rows = resources.value.filter((r) => r.avg_hours !== null && r.finished_in_period > 0)
  const n = rows.reduce((s, r) => s + r.finished_in_period, 0)
  return n ? rows.reduce((s, r) => s + (r.avg_hours as number) * r.finished_in_period, 0) / n : null
})
const updatedAt = computed(() =>
  summary.value?.generated_at
    ? new Date(summary.value.generated_at).toLocaleTimeString('vi-VN', {
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
      })
    : '',
)
// Hồ sơ của gói xã mở được danh sách đã lọc ở trang Hồ sơ; loại đối tượng của gói khác chỉ hiện số.
const statusLink = (r: Resource, status: string) =>
  r.name === 'dossiers' ? `/ho-so?status=${encodeURIComponent(status)}` : undefined
const openRows = (r: Resource) =>
  r.by_status
    .filter((s) => !s.final)
    .map((s) => ({ label: statusLabel(s.status), value: s.count, to: statusLink(r, s.status) }))
const doneRows = (r: Resource) =>
  r.by_status
    .filter((s) => s.final)
    .map((s) => ({ label: statusLabel(s.status), value: s.count, to: statusLink(r, s.status) }))
</script>

<template>
  <div class="space-y-4">
    <div class="flex flex-wrap items-end justify-between gap-3">
      <div class="min-w-0">
        <p class="text-sm text-muted">
          Số liệu {{ summary?.tenant_code ? `của đơn vị ${summary.tenant_code}` : '' }} từ sổ ghi nhận và quy trình của
          các gói nghiệp vụ, {{ summary ? `từ ${formatDay(summary.from)} đến ${formatDay(summary.to)}` : '' }}.
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-2">
        <div
          class="inline-flex rounded-full border border-slate-200 bg-white p-0.5"
          role="group"
          aria-label="Khoảng thời gian"
        >
          <button
            v-for="p in PERIODS"
            :key="p.days"
            type="button"
            :aria-pressed="days === p.days"
            :class="[
              'rounded-full px-3 py-1 text-sm font-semibold transition',
              days === p.days ? 'bg-brand-700 text-white' : 'text-slate-700 hover:bg-slate-100',
            ]"
            @click="days = p.days"
          >
            {{ p.label }}
          </button>
        </div>
        <button type="button" class="btn-outline !px-3 !py-1.5 !text-xs" :disabled="pending" @click="refresh()">
          <RefreshCw :size="14" :class="pending ? 'animate-spin' : ''" /> Cập nhật
        </button>
      </div>
    </div>

    <p v-if="error" class="rounded-lg border border-rose-200 bg-rose-50 p-3 text-sm text-rose-800" role="alert">
      Không tải được số liệu điều hành: {{ error.statusMessage || error.message }}
    </p>

    <div class="grid grid-cols-2 gap-3 lg:grid-cols-3 xl:grid-cols-5" aria-live="polite">
      <div class="stat-tile flex items-center gap-3">
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-blue-50 text-blue-600"><Inbox :size="22" /></span>
        <div>
          <p class="text-xs font-bold text-slate-600">Mới trong {{ days }} ngày</p>
          <p class="text-2xl font-extrabold tabular-nums">{{ formatNumber(totals.new) }}</p>
        </div>
      </div>
      <div class="stat-tile flex items-center gap-3">
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-green-50 text-green-600"
          ><CheckCircle2 :size="22"
        /></span>
        <div>
          <p class="text-xs font-bold text-slate-600">Đã xong trong {{ days }} ngày</p>
          <p class="text-2xl font-extrabold tabular-nums">{{ formatNumber(totals.finished) }}</p>
        </div>
      </div>
      <NuxtLink to="/ho-so" class="stat-tile flex items-center gap-3 hover:border-brand-300"
        ><span class="grid h-11 w-11 place-items-center rounded-xl bg-amber-50 text-amber-600"
          ><Clock3 :size="22"
        /></span>
        <div>
          <p class="text-xs font-bold text-slate-600">Đang xử lý</p>
          <p class="text-2xl font-extrabold tabular-nums">{{ formatNumber(totals.open) }}</p>
        </div></NuxtLink
      >
      <NuxtLink to="/ho-so?status=overdue" class="stat-tile flex items-center gap-3 hover:border-rose-300"
        ><span class="grid h-11 w-11 place-items-center rounded-xl bg-rose-50 text-rose-600"
          ><AlertTriangle :size="22"
        /></span>
        <div>
          <p class="text-xs font-bold text-slate-600">Đang quá hạn</p>
          <p class="text-2xl font-extrabold tabular-nums" :class="totals.overdue ? 'text-rose-700' : ''">
            {{ formatNumber(totals.overdue) }}
          </p>
        </div></NuxtLink
      >
      <div class="stat-tile col-span-2 flex items-center gap-3 lg:col-span-1">
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-violet-50 text-violet-600"
          ><Timer :size="22"
        /></span>
        <div>
          <p class="text-xs font-bold text-slate-600">Thời gian xử lý trung bình</p>
          <p class="text-2xl font-extrabold">{{ formatDuration(avgHours) }}</p>
        </div>
      </div>
    </div>

    <section class="panel p-5">
      <div class="mb-2 flex flex-wrap items-baseline justify-between gap-2">
        <h3 class="section-label !mb-0"><Activity :size="21" class="text-brand-600" />Mới và đã xong theo ngày</h3>
        <p class="text-xs text-muted">
          {{ formatNumber(totals.events) }} bước đã ghi sổ · cập nhật lúc {{ updatedAt }}
        </p>
      </div>
      <OpsTrendChart :daily="summary?.daily || []" new-label="Mới gửi" finished-label="Đã xong" />
    </section>

    <section v-for="r in resources" :key="r.name" class="grid gap-3 lg:grid-cols-2">
      <div class="panel p-5">
        <h3 class="section-label"><Clock3 :size="21" class="text-amber-600" />{{ r.label }} đang ở bước nào</h3>
        <OpsBarList :items="openRows(r)" color="#d97706" empty="Không có đối tượng nào đang chờ xử lý." />
        <p v-if="r.overdue" class="mt-3 text-sm text-rose-700">
          <b>{{ r.overdue }}</b> đang quá hạn, cần ưu tiên.
        </p>
      </div>
      <div class="panel p-5">
        <h3 class="section-label"><CheckCircle2 :size="21" class="text-green-600" />{{ r.label }} đã kết thúc</h3>
        <OpsBarList :items="doneRows(r)" color="#16a34a" empty="Chưa có đối tượng nào kết thúc." />
        <p class="mt-3 text-sm text-muted">
          Trong {{ days }} ngày: {{ r.finished_in_period }} đã xong, thời gian từ lúc gửi tới lúc xong trung bình
          {{ formatDuration(r.avg_hours) }}.
        </p>
      </div>
    </section>

    <div v-if="data?.widgets?.length" class="grid gap-3 lg:grid-cols-2">
      <section v-for="w in data.widgets" :key="`${w.module}:${w.rpc}`" class="panel p-5">
        <h3 class="section-label">{{ w.title }}</h3>
        <p v-if="w.error" class="text-sm text-rose-700" role="alert">{{ w.error }}</p>
        <OpsBarList v-else :items="w.items" :unit="w.unit" />
      </section>
    </div>

    <DataLake />

    <DataGovernance :governance="summary?.governance" :widgets="data?.widgets" />
  </div>
</template>
