<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { Activity, ExternalLink, RefreshCw } from 'lucide-vue-next'
const config = useRuntimeConfig()
const eventStats = ref<Record<string, number> | null>(null)
const eventStatsError = ref(false)
const { api } = useApi()
async function loadEventStats() {
  try {
    eventStats.value = await api<Record<string, number>>('/rpc/event_bus_overview')
    eventStatsError.value = false
  } catch {
    eventStats.value = null
    eventStatsError.value = true
  }
}
const grafana = computed(() => {
  try {
    const u = new URL(config.public.grafanaUrl)
    return ['http:', 'https:'].includes(u.protocol) && !u.username && !u.password ? u.href : ''
  } catch {
    return ''
  }
})
const { data, refresh, pending, error } = useFetch<{
  enabled: boolean
  state?: string
  values: Record<string, number | null>
  services?: { name: string; state: string }[]
  alerts?: { name: string; severity: string; job: string }[] | null
  checkedAt?: string
}>('/api/giam-sat')
const fmt = (key: string) => {
  const v = data.value?.values?.[key]
  return v == null ? '—' : v.toLocaleString('vi-VN', { maximumFractionDigits: 2 })
}
// Ô của gói thiết bị (telemetry) và đo máy Linux (node exporter) chỉ hiện khi có số liệu, để trang không đầy dấu —.
const tiles = computed(() => [
  { label: 'Dịch vụ lõi phản hồi', value: fmt('up') + ' / ' + fmt('total') },
  { label: 'Request / giây', value: fmt('requests') },
  { label: 'API p95 (ms)', value: fmt('latency') },
  { label: 'Cảnh báo đang hoạt động', value: fmt('alerts') },
  ...[
    { key: 'hot', label: 'Telemetry nóng' },
    { key: 'cold', label: 'Telemetry lạnh' },
    { key: 'cpu', label: 'CPU Linux host/VM (%)' },
    { key: 'ram', label: 'RAM Linux host/VM (%)' },
  ]
    .filter((t) => data.value?.values?.[t.key] != null)
    .map((t) => ({ label: t.label, value: fmt(t.key) })),
])
let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  void loadEventStats()
  timer = setInterval(() => {
    void refresh()
    void loadEventStats()
  }, 15000)
})
onBeforeUnmount(() => {
  if (timer) clearInterval(timer)
})
</script>
<template>
  <section class="space-y-5">
    <header class="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 class="text-2xl font-bold text-brand-800">Giám sát hệ thống</h1>
        <p class="mt-1 text-sm text-slate-600">
          Chỉ số vận hành thực tế từ Prometheus; phân tích chuyên sâu bằng Grafana.
        </p>
      </div>
      <button class="rounded-lg border px-3 py-2 text-sm font-semibold" :disabled="pending" @click="refresh()">
        <RefreshCw class="inline h-4 w-4" /> Làm mới
      </button>
    </header>
    <section class="rounded-xl border bg-white p-4 space-y-2">
      <h2 class="font-bold">Hàng đợi sự kiện nghiệp vụ</h2>
      <p v-if="eventStatsError" class="text-sm text-slate-600">Chưa tải được số liệu hàng đợi.</p>
      <dl v-else-if="eventStats" class="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <div v-for="metric in [{ key: 'events', label: 'Sự kiện' }, { key: 'pending', label: 'Đang chờ' }, { key: 'done', label: 'Đã xử lý' }, { key: 'dead', label: 'Hết lượt thử' }, { key: 'cancelled', label: 'Đã hủy' }]" :key="metric.key">
          <dt class="text-sm text-slate-600">{{ metric.label }}</dt>
          <dd class="text-xl font-bold">{{ eventStats[metric.key] ?? '—' }}</dd>
        </div>
      </dl>
      <p v-else class="text-sm text-slate-600">Đang đọc số liệu…</p>
    </section>
    <p v-if="error" role="alert" class="rounded-lg bg-red-50 p-3 text-sm text-red-700">
      Không tải được dữ liệu giám sát.
    </p>
    <!-- Giám sát là phần tùy chọn (profile monitoring): chưa bật thì chỉ hướng dẫn cách bật, không hiện bảng số trống. -->
    <div v-else-if="data && !data.enabled" class="rounded-xl border bg-white p-5 space-y-3">
      <h2 class="font-bold text-lg"><Activity class="inline h-5 w-5" /> Giám sát hệ thống chưa bật</h2>
      <p class="text-sm text-slate-600">
        Prometheus, Grafana, Alertmanager là phần tùy chọn, cần thêm khoảng 0,5 GB RAM. Hệ thống vẫn chạy bình thường
        khi chưa bật; tình trạng từng dịch vụ xem ở trang Tình trạng hệ thống.
      </p>
      <p class="text-sm text-slate-600">Bật trên máy chủ (thư mục mã nguồn):</p>
      <pre class="overflow-x-auto rounded-lg bg-slate-900 p-3 text-sm text-slate-100">
make secrets          # sinh bí mật cho Grafana nếu .env còn thiếu
make monitoring-up</pre
      >
      <p class="text-sm text-slate-600">
        Sau đó trang này hiện số liệu thật; Grafana mở ở {{ grafana || 'http://localhost:3300' }}.
      </p>
    </div>
    <p v-if="data?.enabled && data.state !== 'available'" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-800">
      Dữ liệu giám sát thiếu hoặc chưa sẵn sàng ({{ data.state }}). Không thể kết luận dịch vụ đang khỏe.
    </p>
    <div v-if="data?.enabled" class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
      <div v-for="item in tiles" :key="item.label" class="rounded-xl border bg-white p-4">
        <p class="text-sm text-slate-600">{{ item.label }}</p>
        <p class="mt-2 text-2xl font-bold text-brand-800">{{ item.value }}</p>
      </div>
    </div>
    <div v-if="data?.enabled" class="rounded-xl border bg-white p-4 space-y-2">
      <h2 class="font-bold">Trạng thái từng dịch vụ lõi</h2>
      <div v-for="svc in data.services || []" :key="svc.name" class="flex justify-between border-b py-2 text-sm">
        <span>{{ svc.name }}</span
        ><b
          :class="
            svc.state === 'healthy' ? 'text-green-700' : svc.state === 'unhealthy' ? 'text-red-700' : 'text-slate-500'
          "
          >{{
            svc.state === 'healthy' ? 'Hoạt động' : svc.state === 'unhealthy' ? 'Không phản hồi' : 'Chưa xác định'
          }}</b
        >
      </div>
      <p class="text-xs text-slate-500">
        Kiểm tra lúc {{ data.checkedAt ? new Date(data.checkedAt).toLocaleString('vi-VN') : '—' }}. Mẫu health probe quá
        60 giây được xem là chưa xác định.
      </p>
      <h2 class="font-bold pt-2">Cảnh báo đang hoạt động</h2>
      <p v-if="data.alerts == null" class="text-sm text-slate-500">Không lấy được cảnh báo.</p>
      <p v-else-if="!data.alerts.length" class="text-sm">Không có cảnh báo firing tại lần truy vấn này.</p>
      <div v-for="(a, i) in data.alerts || []" :key="i" class="flex flex-wrap justify-between gap-2 text-sm">
        <span>{{ a.name }} {{ a.job }}</span
        ><b>{{ a.severity }}</b>
      </div>
    </div>
    <div v-if="data?.enabled" class="rounded-xl border bg-white p-5 space-y-3">
      <h2 class="font-bold text-lg"><Activity class="inline h-5 w-5" /> Grafana Dashboard</h2>
      <p class="text-sm text-slate-600">
        Giám sát hạ tầng, Gateway, PostgreSQL, IT/OT và dữ liệu lạnh. Grafana sử dụng đăng nhập quản trị riêng; không
        chuyển token CommuneOS.
      </p>
      <a
        v-if="grafana"
        :href="grafana"
        target="_blank"
        rel="noopener noreferrer"
        class="inline-flex gap-2 items-center rounded-lg bg-brand-700 px-4 py-2 font-semibold text-white"
        >Mở Grafana Dashboard <ExternalLink class="h-4 w-4"
      /></a>
      <p v-else class="text-sm text-slate-500">Chưa cấu hình đường dẫn Grafana.</p>
    </div>
    <p v-if="data?.enabled" class="text-xs text-slate-500">
      Dấu —: chưa có mẫu metrics hoặc dịch vụ không truy cập được. Tự làm mới mỗi 15 giây.
    </p>
  </section>
</template>
