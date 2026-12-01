<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { Bot, Play } from 'lucide-vue-next'

// Quản trị và giám sát tác tử AI của mọi gói (core/db/init/14-tac-tu.sql). Trang gọi API lõi:
//   POST /rest/rpc/agent_overview      tác tử, lịch chạy, lỗi gần nhất, số đề xuất toàn hệ thống theo trạng thái
//   POST /rest/rpc/agent_set_enabled   bật, tắt một tác tử
//   POST /rest/rpc/agent_run_now       chạy ngay mọi tác tử đang bật
// Quản trị chỉ thấy số lượng; nội dung đề xuất (hồ sơ của đơn vị) chỉ cán bộ đơn vị đó thấy.
interface Agent {
  module: string
  name: string
  title: string
  description: string
  approver: 'leader' | 'staff'
  everyMinutes: number
  enabled: boolean
  lastRunAt: string | null
  lastCreated: number
  lastError: string | null
  runs: number
  failures: number
  pending: number
  approved: number
  rejected: number
  failed: number
  expired: number
}

const { api } = useApi()
const { modules, tenantModules, load: loadModules } = useModules()
const agents = ref<Agent[]>([])
const loading = ref(false)
const busy = ref<string | null>(null)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)

// Gom theo nơi khai báo: tác tử có sẵn của lõi (chạy cho mọi đơn vị), rồi từng gói (chạy cho đơn vị đã bật gói đó).
const groups = computed(() => {
  const names = [...new Set(agents.value.map((a) => a.module))].sort((x, y) =>
    x === 'core' ? -1 : y === 'core' ? 1 : x.localeCompare(y),
  )
  return names.map((name) => {
    const tenants = tenantModules.value.filter((m) => m.module === name).length
    return {
      name,
      title: name === 'core' ? 'Có sẵn trong lõi' : `Gói ${modules.value.find((m) => m.name === name)?.title ?? name}`,
      note:
        name === 'core'
          ? 'Chạy cho mọi đơn vị, với mọi gói có quy trình; gói không phải khai báo.'
          : `Chạy cho ${tenants} đơn vị đang dùng gói này.`,
      agents: agents.value.filter((a) => a.module === name),
    }
  })
})

const approvalRate = (a: Agent) => {
  const decided = a.approved + a.rejected
  return decided ? `${Math.round((100 * a.approved) / decided)}%` : '—'
}

async function load() {
  loading.value = true
  error.value = null
  try {
    agents.value = await api<Agent[]>('/rpc/agent_overview', { method: 'POST', body: {} })
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    loading.value = false
  }
}

async function toggle(a: Agent) {
  busy.value = `${a.module}/${a.name}`
  error.value = null
  try {
    await api('/rpc/agent_set_enabled', {
      method: 'POST',
      body: { p_module: a.module, p_name: a.name, p_enabled: !a.enabled },
    })
    await load()
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    busy.value = null
  }
}

async function runNow() {
  busy.value = 'run'
  error.value = null
  notice.value = null
  try {
    const r = await api<{ agents: number; created: number }>('/rpc/agent_run_now', { method: 'POST', body: {} })
    notice.value = `Đã chạy ${r.agents} tác tử, tạo ${r.created} đề xuất mới.`
    await load()
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    busy.value = null
  }
}

onMounted(() => {
  load()
  loadModules()
})
</script>

<template>
  <section>
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h1 class="text-2xl font-bold">Tác tử AI</h1>
        <p class="mt-2 max-w-2xl text-slate-600">
          Tác tử đọc dữ liệu và đề xuất việc cần làm cho cán bộ đơn vị. Lõi có sẵn tác tử theo dõi tiến độ cho mọi gói;
          gói có thể thêm tác tử nghiệp vụ riêng. Tác tử không tự thực hiện: cán bộ duyệt thì lõi mới làm bằng quyền của
          cán bộ đó, mọi quyết định ghi vào sổ ghi nhận. Mô hình AI chạy trên máy chủ tóm tắt lý do.
        </p>
      </div>
      <button
        type="button"
        class="inline-flex h-11 items-center gap-2 rounded-md bg-brand-700 px-4 font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
        :disabled="busy !== null || !agents.some((a) => a.enabled)"
        @click="runNow"
      >
        <Play class="h-4 w-4" aria-hidden="true" />
        {{ busy === 'run' ? 'Đang chạy...' : 'Chạy ngay' }}
      </button>
    </div>

    <p v-if="error" role="alert" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
      {{ error }}
    </p>
    <p v-if="notice" role="status" class="mt-6 rounded-md bg-green-50 px-3 py-2 text-sm font-medium text-green-800">
      {{ notice }}
    </p>

    <p v-if="!loading && !agents.length && !error" class="mt-6 text-slate-600">
      Chưa có gói nào khai báo tác tử (mục "agents" trong module.json).
    </p>

    <section v-for="g in groups" :key="g.name" class="mt-8">
      <h2 class="text-lg font-semibold">{{ g.title }}</h2>
      <p class="mt-1 text-sm text-slate-600">{{ g.note }}</p>
      <div class="mt-3 grid gap-4 lg:grid-cols-2">
        <article
          v-for="a in g.agents"
          :key="`${a.module}/${a.name}`"
          class="rounded-lg border bg-white p-4"
          :class="a.lastError ? 'border-red-300' : 'border-slate-200'"
        >
          <div class="flex items-start gap-3">
            <Bot class="mt-0.5 h-5 w-5 shrink-0 text-brand-700" aria-hidden="true" />
            <div class="min-w-0 flex-1">
              <h3 class="font-semibold">{{ a.title }}</h3>
            </div>
            <button
              type="button"
              role="switch"
              :aria-checked="a.enabled"
              :aria-label="`${a.enabled ? 'Tắt' : 'Bật'} tác tử ${a.title}`"
              class="inline-flex h-9 items-center rounded-md border px-3 text-sm font-semibold disabled:opacity-60"
              :class="
                a.enabled
                  ? 'border-green-300 bg-green-50 text-green-800'
                  : 'border-slate-300 bg-slate-50 text-slate-700'
              "
              :disabled="busy !== null"
              @click="toggle(a)"
            >
              {{ a.enabled ? 'Đang bật' : 'Đã tắt' }}
            </button>
          </div>
          <p class="mt-2 text-sm text-slate-700">{{ a.description }}</p>
          <dl class="mt-3 grid grid-cols-2 gap-x-4 gap-y-1 text-sm sm:grid-cols-3">
            <div>
              <dt class="text-slate-500">Người duyệt</dt>
              <dd>{{ a.approver === 'leader' ? 'Lãnh đạo' : 'Cán bộ' }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Lịch chạy</dt>
              <dd>mỗi {{ a.everyMinutes }} phút</dd>
            </div>
            <div>
              <dt class="text-slate-500">Lần chạy gần nhất</dt>
              <dd>{{ a.lastRunAt ? formatDateTime(a.lastRunAt) : 'Chưa chạy' }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Chờ duyệt</dt>
              <dd>{{ a.pending }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Đã duyệt / từ chối</dt>
              <dd>{{ a.approved }} / {{ a.rejected }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Tỷ lệ được duyệt</dt>
              <dd>{{ approvalRate(a) }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Thực hiện lỗi</dt>
              <dd>{{ a.failed }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Hết hạn</dt>
              <dd>{{ a.expired }}</dd>
            </div>
            <div>
              <dt class="text-slate-500">Số lần chạy / lỗi</dt>
              <dd>{{ a.runs }} / {{ a.failures }}</dd>
            </div>
          </dl>
          <p v-if="a.lastError" class="mt-3 rounded-md bg-red-50 px-3 py-2 text-sm text-red-700">
            Lỗi lần chạy gần nhất: {{ a.lastError }}
          </p>
        </article>
      </div>
    </section>
  </section>
</template>
