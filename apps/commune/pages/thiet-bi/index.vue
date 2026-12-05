<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
type Device = {
  device_id: string
  kind: string
  value: number | null
  measured_at: string | null
  last_seen: string | null
  label: string
  location: string
  connection_state: string
  health_state: string
}
type Incident = { id: string; title: string; detail: string; status: string; created_at: string }
type Config = {
  device_id: string
  kind: string
  label: string
  location: string
  normal_value: number
  threshold: number
  manual_value: number | null
  enabled: boolean
  interval_seconds: number
  cooldown_seconds: number
}
type Warm = {
  device_id: string
  kind: string
  bucket: string
  samples: number
  min_value: number
  max_value: number
  avg: number
}
type Job = { id: string; state: string; attempts: number; rows: number; error_code: string | null }
type Archive = {
  id: string
  row_count: number
  archived_at: string
  min_time: string
  max_time: string
  sha256: string
  source_dataset: string
  schema_version: number
}
const { data: auth } = useNuxtData<{ role?: string }>('staff-auth')
const connectionLabels: Record<string, string> = {
  offline: 'Mất kết nối',
  online: 'Đang kết nối',
  disabled: 'Đã tắt',
  waiting: 'Chờ dữ liệu',
}
const incidentLabels: Record<string, string> = {
  submitted: 'Chờ tiếp nhận',
  acknowledged: 'Chờ phân công',
  assigned: 'Đang khắc phục',
  resolved: 'Chờ xác minh',
  approved: 'Đã hoàn tất',
  rejected: 'Không xác nhận',
}
const { data, pending, error, refresh } = await useFetch<{
  devices: Device[]
  inventory: Device[]
  incidents: Incident[]
  hot_rows: number
  archives: Archive[]
  config: Config[]
  warm: Warm[]
  jobs: Job[]
  hot_days: number | null
}>('/api/iot', { key: 'iot-snapshot' })
const edit = ref({
  p_device: '',
  p_kind: 'temperature',
  p_label: '',
  p_location: '',
  p_normal: 27.5,
  p_threshold: 35,
  p_manual: null as number | null,
  p_enabled: true,
  p_interval: 5,
  p_cooldown: 60,
})
type HistoryGroup = { kind: string; count: number; min: number; max: number; avg: number }
type Query = {
  id: string
  start_time: string
  end_time: string
  state: string
  result?: { groups: HistoryGroup[]; archives: number; matched_rows: number }
  error_code?: string
}
const { data: historyQueries, refresh: refreshHistory, error: historyError } = useFetch<Query[]>('/api/iot/history')
const startDate = ref(new Date(Date.now() - 7 * 86400000).toISOString().slice(0, 10))
const endDate = ref(new Date(Date.now() + 86400000).toISOString().slice(0, 10))
const queryBusy = ref(false)
const queryError = ref('')
async function requestHistory() {
  queryBusy.value = true
  queryError.value = ''
  try {
    await $fetch('/api/iot/history', {
      method: 'POST',
      body: { p_start: startDate.value + 'T00:00:00Z', p_end: endDate.value + 'T00:00:00Z' },
    })
    await refreshHistory()
  } catch {
    queryError.value = 'Không tạo được truy vấn. Chọn khoảng tối đa 31 ngày hoặc chờ tác vụ đang chạy.'
  } finally {
    queryBusy.value = false
  }
}
const manual = ref(false)
const days = ref(7)
const configError = ref('')
const configBusy = ref(false)
const configSuccess = ref('')
function loadConfig(d: Config) {
  edit.value = {
    p_device: d.device_id,
    p_kind: d.kind,
    p_label: d.label,
    p_location: d.location,
    p_normal: d.normal_value,
    p_threshold: d.threshold,
    p_manual: d.manual_value,
    p_enabled: d.enabled,
    p_interval: d.interval_seconds,
    p_cooldown: d.cooldown_seconds,
  }
  manual.value = d.manual_value !== null
}
async function saveConfig() {
  if (configBusy.value) return
  configBusy.value = true
  configError.value = ''
  configSuccess.value = ''
  try {
    const payload = { ...edit.value, p_manual: manual.value ? Number(edit.value.p_manual) : null }
    await $fetch('/api/iot/config', { method: 'POST', body: payload })
    configSuccess.value = 'Đã lưu cấu hình; simulator sẽ đọc trong vòng vài giây nếu đang chạy.'
    await refresh()
  } catch {
    configError.value = 'Không lưu được. Kiểm tra quyền, mã thiết bị và khoảng giá trị.'
  } finally {
    configBusy.value = false
  }
}
async function saveRetention() {
  if (configBusy.value) return
  configBusy.value = true
  configError.value = ''
  configSuccess.value = ''
  try {
    await $fetch('/api/iot/retention', { method: 'POST', body: { p_days: days.value } })
    configSuccess.value = 'Đã lưu chính sách cho batch mới.'
    await refresh()
  } catch {
    configError.value = 'Không lưu được chính sách.'
  } finally {
    configBusy.value = false
  }
}
const note = ref('')
const saving = ref(false)
const actionError = ref('')
const units: Record<string, string> = { temperature: '°C', humidity: '%', water: 'm', pm25: 'µg/m³' }
const format = (s: string | null) => (s ? new Date(s).toLocaleString('vi-VN') : '—')
let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  timer = setInterval(() => {
    void refresh()
    void refreshHistory()
  }, 5000)
})
onBeforeUnmount(() => {
  if (timer) clearInterval(timer)
})
async function act(id: string, action: string, expectedStatus: string) {
  if (saving.value) return
  if (['rejected', 'resolved'].includes(action) && !note.value.trim()) {
    actionError.value = 'Cần ghi kết quả xử lý hoặc lý do từ chối.'
    return
  }
  saving.value = true
  actionError.value = ''
  try {
    await $fetch('/api/iot/actions', { method: 'POST', body: { id, action, expectedStatus, note: note.value } })
    note.value = ''
    await refresh()
  } catch {
    actionError.value = 'Không xử lý được sự cố. Kiểm tra quyền hoặc thử tải lại.'
  } finally {
    saving.value = false
  }
}
</script>
<template>
  <section class="space-y-5">
    <IncidentRiskPriority v-if="auth?.role === 'admin'" />
    <div class="flex flex-wrap items-center justify-between gap-2">
      <p class="text-sm text-slate-600">
        Thiết bị ảo • MQTT thực • dữ liệu cập nhật mỗi 5 giây. Ngưỡng chỉ phục vụ mô phỏng.
      </p>
      <button class="btn-primary" :disabled="pending" @click="refresh()">Làm mới</button>
    </div>
    <p v-if="error" role="alert" class="rounded-lg bg-red-50 p-3 text-red-700">
      Không tải được dữ liệu. Kiểm tra gói đã bật cho đơn vị và worker đã chạy.
    </p>
    <div v-else class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
      <article v-for="d in data?.inventory || []" :key="d.device_id" class="rounded-xl border bg-white p-4">
        <p class="text-sm font-semibold">{{ d.device_id }}</p>
        <p class="text-2xl font-bold" :class="d.health_state === 'warning' ? 'text-red-700' : 'text-brand-800'">
          {{ d.value?.toLocaleString('vi-VN', { maximumFractionDigits: 2 }) ?? '—' }} {{ units[d.kind] }}
        </p>
        <p class="text-xs text-slate-600">{{ d.label }} · {{ d.location || '—' }} · {{ format(d.measured_at) }}</p>
        <p
          class="text-xs"
          :class="
            d.connection_state === 'offline'
              ? 'text-red-700'
              : d.connection_state === 'online'
                ? 'text-green-700'
                : 'text-slate-500'
          "
        >
          {{ connectionLabels[d.connection_state] ?? 'Chưa rõ' }}
        </p>
      </article>
    </div>
    <div v-if="!error && data && auth?.role === 'admin'" class="rounded-xl border bg-white p-4 space-y-3">
      <h2 class="font-bold">Điều khiển thiết bị mô phỏng</h2>
      <p class="text-sm text-slate-600">
        Cấu hình trong database; simulator phát dữ liệu MQTT thực. Chọn thiết bị để chỉnh sửa hoặc nhập mã mới (tối đa
        100 thiết bị).
      </p>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="c in data?.config || []"
          :key="c.device_id"
          class="rounded-lg border p-2 text-sm"
          @click="loadConfig(c)"
        >
          {{ c.device_id }} · {{ c.enabled ? 'Bật' : 'Tắt' }}
        </button>
      </div>
      <form class="grid gap-3 sm:grid-cols-2" @submit.prevent="saveConfig">
        <label
          >Mã thiết bị<input v-model="edit.p_device" required pattern="[A-Z0-9-]{1,48}" class="field w-full"
        /></label>
        <label
          >Loại<select v-model="edit.p_kind" class="field w-full">
            <option value="temperature">Nhiệt độ</option>
            <option value="humidity">Độ ẩm</option>
            <option value="water">Mực nước</option>
            <option value="pm25">PM2.5</option>
          </select></label
        >
        <label>Tên<input v-model="edit.p_label" required maxlength="100" class="field w-full" /></label>
        <label>Vị trí<input v-model="edit.p_location" maxlength="100" class="field w-full" /></label>
        <label
          >Giá trị bình thường<input
            v-model.number="edit.p_normal"
            required
            type="number"
            step="any"
            class="field w-full"
        /></label>
        <label
          >Ngưỡng cảnh báo ≥<input
            v-model.number="edit.p_threshold"
            required
            type="number"
            step="any"
            class="field w-full"
        /></label>
        <label
          >Chu kỳ gửi (giây)<input
            v-model.number="edit.p_interval"
            required
            type="number"
            min="2"
            max="60"
            class="field w-full"
        /></label>
        <label
          >Cooldown (giây)<input
            v-model.number="edit.p_cooldown"
            required
            type="number"
            min="10"
            max="3600"
            class="field w-full"
        /></label>
        <label><input v-model="edit.p_enabled" type="checkbox" /> Bật thiết bị</label>
        <label><input v-model="manual" type="checkbox" /> Điều khiển giá trị thủ công</label>
        <label v-if="manual"
          >Giá trị gửi thực qua MQTT<input
            v-model.number="edit.p_manual"
            required
            type="number"
            step="any"
            class="field w-full"
        /></label>
        <button class="btn-primary" :disabled="configBusy">Lưu cấu hình</button>
      </form>
      <form class="flex flex-wrap items-end gap-3" @submit.prevent="saveRetention">
        <label
          >Thời gian giữ hot (ngày; hiện tại {{ data?.hot_days ?? '—' }})<input
            v-model.number="days"
            min="1"
            max="365"
            type="number"
            required
            class="field w-full" /></label
        ><button class="btn-primary" :disabled="configBusy">Lưu chính sách</button>
      </form>
      <p v-if="configError" role="alert" class="text-red-700 text-sm">{{ configError }}</p>
      <p v-if="configSuccess" role="status" class="text-green-700 text-sm">{{ configSuccess }}</p>
    </div>
    <div v-if="!error && data" class="rounded-xl border bg-white p-4 space-y-3">
      <h2 class="font-bold">Cảnh báo và quy trình xử lý</h2>
      <p class="text-sm text-slate-600">
        Flowable: cán bộ tiếp nhận → lãnh đạo phân công → cán bộ báo cáo khắc phục → lãnh đạo xác minh. Xác nhận chỉ khi
        thiết bị mô phỏng đã phục hồi.
      </p>
      <label class="block text-sm"
        >Ghi chú xử lý<textarea v-model="note" maxlength="500" class="field mt-1 w-full" rows="2" />
      </label>
      <p v-if="actionError" role="alert" class="text-red-700 text-sm">{{ actionError }}</p>
      <p v-if="!data?.incidents?.length" class="text-sm text-slate-500">Chưa có sự cố.</p>
      <article v-for="i in data?.incidents || []" :key="i.id" class="rounded-lg border p-3">
        <div class="flex flex-wrap justify-between gap-2">
          <div>
            <p class="font-semibold">{{ i.title }} • {{ i.id }}</p>
            <p class="text-sm text-slate-600">{{ i.detail }} — {{ format(i.created_at) }}</p>
          </div>
          <span class="text-sm font-semibold" :class="i.status === 'submitted' ? 'text-red-700' : 'text-slate-600'">{{
            incidentLabels[i.status] || i.status
          }}</span>
        </div>
        <div class="mt-2 flex flex-wrap gap-2">
          <button
            v-if="i.status === 'submitted' && auth?.role === 'officer'"
            class="btn-primary"
            :disabled="saving"
            @click="act(i.id, 'acknowledged', i.status)"
          >
            Tiếp nhận
          </button>
          <button
            v-if="i.status === 'acknowledged' && auth?.role === 'admin'"
            class="btn-primary"
            :disabled="saving"
            @click="act(i.id, 'assigned', i.status)"
          >
            Phân công đội kỹ thuật
          </button>
          <button
            v-if="i.status === 'assigned' && auth?.role === 'officer'"
            class="btn-primary"
            :disabled="saving"
            @click="act(i.id, 'resolved', i.status)"
          >
            Báo cáo khắc phục
          </button>
          <button
            v-if="i.status === 'resolved' && auth?.role === 'admin'"
            class="btn-primary"
            :disabled="saving"
            @click="act(i.id, 'approved', i.status)"
          >
            Xác minh hoàn tất</button
          ><button
            v-if="!['approved', 'rejected'].includes(i.status) && auth?.role === 'admin'"
            class="rounded-lg border px-3 py-2 text-sm"
            :disabled="saving"
            @click="act(i.id, 'rejected', i.status)"
          >
            Không xác nhận (ghi lý do)
          </button>
        </div>
      </article>
    </div>
    <div class="rounded-xl border bg-white p-4 space-y-2">
      <h2 class="font-bold">Dữ liệu nóng và lưu trữ lạnh</h2>
      <p class="text-sm">Hot rows: {{ data?.hot_rows ?? '—' }}</p>
      <p class="text-sm text-slate-600">100 bản lưu trữ gần nhất (Parquet, chỉ hiện metadata trong đơn vị).</p>
      <div class="overflow-x-auto">
        <table class="w-full text-left text-xs">
          <thead>
            <tr>
              <th class="p-2">Lưu trữ</th>
              <th class="p-2">Số dòng</th>
              <th class="p-2">Nguồn / schema</th>
              <th class="p-2">SHA-256</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="a in data?.archives || []" :key="a.id" class="border-t">
              <td class="p-2">{{ format(a.archived_at) }}</td>
              <td class="p-2">{{ a.row_count }}</td>
              <td class="p-2">{{ a.source_dataset }} v{{ a.schema_version }}</td>
              <td class="p-2 font-mono break-all">{{ a.sha256 }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    <div class="rounded-xl border bg-white p-4 space-y-3">
      <h2 class="font-bold">Dữ liệu ấm — tổng hợp theo giờ (UTC)</h2>
      <p class="text-sm text-slate-600">
        200 nhóm mới nhất, cập nhật khi tiếp nhận sự kiện duy nhất; không cộng trùng khi chuyển lạnh.
      </p>
      <div class="overflow-x-auto">
        <table class="w-full text-xs text-left">
          <thead>
            <tr>
              <th>Thiết bị</th>
              <th>Giờ</th>
              <th>Số mẫu</th>
              <th>Min</th>
              <th>Max</th>
              <th>TB</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="w in data?.warm || []" :key="w.device_id + w.bucket" class="border-t">
              <td class="p-2">{{ w.device_id }}</td>
              <td>{{ format(w.bucket) }}</td>
              <td>{{ w.samples }}</td>
              <td>{{ w.min_value.toFixed(2) }}</td>
              <td>{{ w.max_value.toFixed(2) }}</td>
              <td>{{ w.avg.toFixed(2) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    <div class="rounded-xl border bg-white p-4 space-y-3">
      <h2 class="font-bold">Nhật ký chuyển tầng & phả hệ</h2>
      <p class="text-sm text-slate-600">
        MQTT → telemetry → tổng hợp theo giờ / Parquet. Job được giữ lại và retry cùng ID.
      </p>
      <article v-for="j in data?.jobs || []" :key="j.id" class="rounded-lg border p-3 text-sm">
        <p class="font-mono break-all">{{ j.id }}</p>
        <p>
          {{ j.state }} · {{ j.rows }} dòng · {{ j.attempts }} lần thử
          <span v-if="j.error_code">· {{ j.error_code }}</span>
        </p>
      </article>
    </div>
    <div class="rounded-xl border bg-white p-4 space-y-3">
      <h2 class="font-bold">Phân tích dữ liệu lạnh — DuckDB</h2>
      <p class="text-sm text-slate-600">
        Truy vấn bất đồng bộ trên Parquet đã xác minh; UTC, ngày kết thúc không bao gồm, tối đa 31 ngày và 20 archive
        khớp. Nếu vượt giới hạn, chọn khoảng hẹp hơn.
      </p>
      <form class="flex flex-wrap items-end gap-3" @submit.prevent="requestHistory">
        <label>Từ ngày<input type="date" v-model="startDate" required class="field w-full" /></label
        ><label>Đến trước ngày<input type="date" v-model="endDate" required class="field w-full" /></label
        ><button
          class="btn-primary"
          :disabled="queryBusy || historyQueries?.some((q) => q.state === 'pending' || q.state === 'running')"
        >
          Truy vấn
        </button>
      </form>
      <p v-if="queryError || historyError" role="alert" class="text-sm text-red-700">
        {{ queryError || 'Không tải được kết quả' }}
      </p>
      <article v-for="q in historyQueries || []" :key="q.id" class="rounded-lg border p-3 text-sm space-y-2">
        <p>
          {{ format(q.start_time) }} – {{ format(q.end_time) }} · <b>{{ q.state }}</b>
        </p>
        <p v-if="q.error_code">Không hoàn thành: {{ q.error_code }}. Kiểm tra worker và thu hẹp khoảng thời gian.</p>
        <div v-if="q.result">
          <p>{{ q.result.archives }} archive · {{ q.result.matched_rows ?? 0 }} mẫu khớp</p>
          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead>
                <tr>
                  <th>Loại</th>
                  <th>Số mẫu</th>
                  <th>Min</th>
                  <th>Max</th>
                  <th>TB</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="g in q.result.groups" :key="g.kind">
                  <td>{{ g.kind }}</td>
                  <td>{{ g.count }}</td>
                  <td>{{ g.min.toFixed(2) }}</td>
                  <td>{{ g.max.toFixed(2) }}</td>
                  <td>{{ g.avg.toFixed(2) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </article>
    </div>
  </section>
</template>
