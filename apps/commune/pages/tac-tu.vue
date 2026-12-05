<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
// Tác tử AI có người duyệt: tác tử của các gói đọc dữ liệu, đề xuất việc cần làm; cán bộ duyệt thì lõi mới thực hiện
// (bằng quyền của cán bộ) và ghi sổ ghi nhận. Đề xuất do lãnh đạo duyệt thì cán bộ chỉ xem.
import { Bot, Check, RefreshCw, Sparkles, X } from 'lucide-vue-next'

interface Proposal {
  id: string
  agent: string
  agent_title: string
  approver: 'leader' | 'staff'
  ref_id: string
  title: string
  reason: string
  ai_note: string | null
  status: 'pending' | 'approved' | 'rejected' | 'failed' | 'expired'
  created_at: string
  decided_at: string | null
  decided_by_name: string | null
  decision_note: string | null
  error: string | null
}
interface Agent {
  name: string
  title: string
  description: string
  approver: 'leader' | 'staff'
  everyMinutes: number
  enabled: boolean
  lastRunAt: string | null
  pending: number
  approved: number
  rejected: number
}

const STATUS: Record<Proposal['status'], { label: string; cls: string }> = {
  pending: { label: 'Chờ duyệt', cls: 'bg-amber-50 text-amber-800' },
  approved: { label: 'Đã duyệt', cls: 'bg-emerald-50 text-emerald-800' },
  rejected: { label: 'Từ chối', cls: 'bg-slate-100 text-slate-700' },
  failed: { label: 'Không thực hiện được', cls: 'bg-rose-50 text-rose-800' },
  expired: { label: 'Hết hạn', cls: 'bg-slate-100 text-slate-600' },
}

const {
  data,
  error,
  pending: loading,
  refresh,
} = await useFetch<{ pending: Proposal[]; recent: Proposal[]; agents: Agent[] }>('/api/tac-tu', {
  key: 'agent-proposals',
})
const { dateTime } = useFormat()
const { data: staffAuth } = useNuxtData<{ role?: string }>('staff-auth')
const isLeader = computed(() => staffAuth.value?.role === 'admin')
const agentFilter = ref('')
const reviewRef = ref('')
function reviewObject(refId: string) {
  agentFilter.value = ''
  reviewRef.value = refId
  limit.value = PAGE
}
// Lọc theo tác tử (kèm số đề xuất đang chờ), mỗi lần hiện 20 đề xuất để danh sách không quá dài.
const PAGE = 20
const limit = ref(PAGE)
const filtered = computed(() =>
  (data.value?.pending || []).filter(
    (p) => (!agentFilter.value || p.agent === agentFilter.value) && (!reviewRef.value || p.ref_id === reviewRef.value),
  ),
)
const shown = computed(() => filtered.value.slice(0, limit.value))
const pendingOf = (agent: string) => (data.value?.pending || []).filter((p) => p.agent === agent).length
watch(agentFilter, () => {
  limit.value = PAGE
})
const busy = ref<string | null>(null)
const rejecting = ref<string | null>(null)
const note = ref('')
const message = ref('')

function startReject(p: Proposal) {
  rejecting.value = p.id
  note.value = ''
}
const canDecide = (p: Proposal) => p.approver === 'staff' || isLeader.value

async function decide(p: Proposal, approve: boolean) {
  busy.value = p.id
  message.value = ''
  try {
    const r = await $fetch<{ status: string; error: string | null }>(`/api/tac-tu/${p.id}`, {
      method: 'POST',
      body: { approve, note: approve ? undefined : note.value.trim() || undefined },
    })
    message.value =
      r.status === 'approved'
        ? `Đã thực hiện: ${p.title}.`
        : r.status === 'rejected'
          ? `Đã từ chối: ${p.title}.`
          : `Không thực hiện được: ${r.error || 'lỗi không rõ'}.`
    rejecting.value = null
    note.value = ''
    await refresh()
  } catch (e) {
    message.value = readableError(e)
  } finally {
    busy.value = null
  }
}
</script>

<template>
  <div class="space-y-4">
    <AgentCoordination v-if="isLeader" @review="reviewObject" />
    <p v-if="reviewRef" class="text-sm text-slate-600">Đang lọc đề xuất đã tải của {{ reviewRef }}.</p>
    <section class="panel p-4">
      <div class="flex flex-wrap items-start gap-3">
        <span class="grid h-10 w-10 shrink-0 place-items-center rounded-full bg-brand-100 text-brand-700"
          ><Bot :size="20"
        /></span>
        <div class="min-w-0 flex-1">
          <h2 class="panel-title">Đề xuất của tác tử AI</h2>
          <p class="text-sm text-slate-600">
            Tác tử đọc dữ liệu hồ sơ và đề xuất việc cần làm. Không việc nào được thực hiện khi chưa có cán bộ duyệt;
            mọi quyết định được ghi vào sổ ghi nhận.
          </p>
        </div>
        <button type="button" class="btn-outline" :disabled="loading" @click="refresh()">
          <RefreshCw :size="15" :class="loading ? 'animate-spin' : ''" />Làm mới
        </button>
      </div>
      <ul v-if="data?.agents?.length" class="mt-4 grid gap-2 sm:grid-cols-2">
        <li v-for="a in data.agents" :key="a.name" class="rounded-lg border border-slate-200 p-3 text-sm">
          <div class="flex items-center justify-between gap-2">
            <span class="font-bold text-ink">{{ a.title }}</span>
            <span
              :class="[
                'rounded-full px-2 py-0.5 text-xs font-semibold',
                a.enabled ? 'bg-emerald-50 text-emerald-800' : 'bg-slate-100 text-slate-600',
              ]"
            >
              {{ a.enabled ? 'Đang chạy' : 'Đã tắt' }}
            </span>
          </div>
          <p class="mt-1 text-slate-600">{{ a.description }}</p>
          <p class="mt-1 text-xs text-slate-500">
            {{ a.approver === 'leader' ? 'Lãnh đạo duyệt' : 'Cán bộ duyệt' }} · chạy mỗi {{ a.everyMinutes }} phút ·
            {{ a.pending }} chờ, {{ a.approved }} đã duyệt, {{ a.rejected }} từ chối
          </p>
        </li>
      </ul>
    </section>

    <p v-if="message" class="rounded-lg border border-brand-200 bg-white p-3 text-sm text-brand-800" role="status">
      {{ message }}
    </p>

    <section class="panel overflow-hidden">
      <div class="flex flex-wrap items-center gap-2 border-b border-slate-100 px-4 py-3">
        <h3 class="mr-2 font-bold text-ink">Chờ duyệt</h3>
        <div class="flex flex-wrap gap-1.5" role="group" aria-label="Lọc theo tác tử">
          <button
            v-for="f in [
              { name: '', title: 'Tất cả', count: data?.pending?.length || 0 },
              ...(data?.agents || []).map((a) => ({ name: a.name, title: a.title, count: pendingOf(a.name) })),
            ]"
            :key="f.name"
            type="button"
            :aria-pressed="agentFilter === f.name"
            :class="[
              'rounded-full border px-3 py-1 text-sm font-semibold transition',
              agentFilter === f.name
                ? 'border-brand-600 bg-brand-600 text-white'
                : 'border-slate-200 bg-white text-slate-700 hover:bg-brand-50',
            ]"
            @click="agentFilter = f.name"
          >
            {{ f.title }} ({{ f.count }})
          </button>
        </div>
      </div>
      <div v-if="error" class="p-5 text-sm text-rose-700">
        Không tải được đề xuất. <button class="font-bold underline" @click="refresh()">Thử lại</button>
      </div>
      <p v-else-if="!filtered.length" class="p-8 text-center text-slate-600">Không có đề xuất nào đang chờ.</p>
      <ul v-else class="divide-y divide-slate-100">
        <li v-for="p in shown" :key="p.id" class="space-y-2 px-4 py-3">
          <div class="flex flex-wrap items-baseline justify-between gap-x-3">
            <NuxtLink :to="`/ho-so/${p.ref_id}`" class="font-bold text-ink hover:text-brand-700">{{
              p.title
            }}</NuxtLink>
            <small class="text-xs text-slate-600">{{ p.agent_title }} · {{ dateTime(p.created_at) }}</small>
          </div>
          <p class="text-sm text-slate-700">{{ p.reason }}</p>
          <p v-if="p.ai_note" class="flex gap-1.5 text-sm text-brand-800">
            <Sparkles :size="15" class="mt-0.5 shrink-0" /><span
              >{{ p.ai_note }} <small class="text-slate-500">(AI cục bộ)</small></span
            >
          </p>
          <div v-if="canDecide(p)" class="flex flex-wrap items-center gap-2">
            <button type="button" class="btn-primary !py-1.5" :disabled="busy === p.id" @click="decide(p, true)">
              <Check :size="15" />Duyệt
            </button>
            <button
              v-if="rejecting !== p.id"
              type="button"
              class="btn-outline !py-1.5"
              :disabled="busy === p.id"
              @click="startReject(p)"
            >
              <X :size="15" />Từ chối
            </button>
            <form v-else class="flex flex-1 flex-wrap gap-2" @submit.prevent="decide(p, false)">
              <label :for="`note-${p.id}`" class="sr-only">Lý do từ chối</label>
              <input
                :id="`note-${p.id}`"
                v-model="note"
                class="field min-w-48 flex-1 !py-1.5"
                maxlength="500"
                placeholder="Lý do (không bắt buộc)"
              />
              <button type="submit" class="btn-outline !py-1.5" :disabled="busy === p.id">Xác nhận từ chối</button>
              <button type="button" class="text-sm font-semibold text-slate-600" @click="rejecting = null">Hủy</button>
            </form>
          </div>
          <p v-else class="text-xs text-slate-500">Chờ lãnh đạo xã duyệt.</p>
        </li>
      </ul>
      <div v-if="filtered.length > shown.length" class="border-t border-slate-100 p-3 text-center">
        <button type="button" class="btn-outline !py-1.5" @click="limit += PAGE">
          Xem thêm ({{ filtered.length - shown.length }} đề xuất)
        </button>
      </div>
    </section>

    <section v-if="data?.recent?.length" class="panel overflow-hidden">
      <h3 class="border-b border-slate-100 px-4 py-3 font-bold text-ink">Quyết định gần đây</h3>
      <ul class="divide-y divide-slate-100">
        <li
          v-for="p in data.recent"
          :key="p.id"
          class="flex flex-wrap items-center gap-x-3 gap-y-1 px-4 py-2.5 text-sm"
        >
          <span :class="['rounded-full px-2 py-0.5 text-xs font-semibold', STATUS[p.status].cls]">{{
            STATUS[p.status].label
          }}</span>
          <span class="min-w-0 flex-1 text-ink">{{ p.title }}</span>
          <small class="text-xs text-slate-600">
            {{ p.decided_by_name || 'Hệ thống' }} · {{ dateTime(p.decided_at)
            }}<template v-if="p.decision_note || p.error"> · {{ p.decision_note || p.error }}</template>
          </small>
        </li>
      </ul>
    </section>
  </div>
</template>
