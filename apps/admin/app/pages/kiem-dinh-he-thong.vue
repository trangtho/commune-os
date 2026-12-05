<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { ArrowRight, RefreshCw } from 'lucide-vue-next'
import { simulateWorkload, type WorkDay } from '~/utils/workload.mjs'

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
const { t, lang } = useLang()
const locale = computed(() => (lang.value === 'en' ? 'en-GB' : 'vi-VN'))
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
const fmt = (value: number | null | undefined) =>
  value?.toLocaleString(locale.value, { maximumFractionDigits: 2 }) ?? '—'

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
  else errors.value.push('quality.processError')
  if (a.status === 'fulfilled') agents.value = a.value
  else errors.value.push('quality.agentsError')
  if (r.status === 'fulfilled') risk.value = r.value?.devices ?? null
  else errors.value.push('quality.riskError')
  busy.value = false
}

async function importEvidence(event: Event) {
  evidence.value = null
  evidenceError.value = ''
  const file = (event.target as HTMLInputElement).files?.[0]
  if (!file) return
  try {
    if (file.size > 256000) throw new Error('quality.tooLarge')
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
      throw new Error('quality.invalidReport')
    }
    evidence.value = value
  } catch {
    evidenceError.value = 'quality.evidenceError'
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

const riskKeys: Record<string, string> = {
  'Vượt ngưỡng': 'quality.signal.exceeded',
  'Mất kết nối': 'quality.signal.offline',
  'Xu hướng tăng có thể chạm ngưỡng': 'quality.signal.rising',
  'Có sự cố đang mở': 'quality.signal.incident',
  'Thiếu dữ liệu mới': 'quality.signal.stale',
}
function riskReason(reason: string) {
  if (!reason) return t('quality.noRisk')
  return reason
    .split('; ')
    .map((part) => (Object.hasOwn(riskKeys, part) ? t(riskKeys[part]) : part))
    .join('; ')
}
function checkStatus(status: string) {
  return ['passed', 'failed', 'not_run'].includes(status) ? t(`quality.${status}`) : status
}
</script>

<template>
  <section class="space-y-5">
    <header>
      <h1 class="text-2xl font-bold text-brand-800">{{ t('quality.title') }}</h1>
      <p class="mt-1 text-sm text-slate-600">{{ t('quality.lead') }}</p>
      <div class="mt-4 flex flex-wrap items-end gap-3">
        <label class="flex flex-col gap-1 text-sm font-semibold text-slate-700">
          {{ t('quality.scope') }}
          <select
            v-model="tenant"
            :disabled="busy"
            class="h-10 min-w-[16rem] max-w-full rounded-lg border border-slate-300 bg-white px-3 text-sm font-normal text-slate-800"
            @change="reload"
          >
            <option value="">{{ t('quality.all') }}</option>
            <option v-for="item in tenants" :key="item.code" :value="item.code">{{ item.name }}</option>
          </select>
        </label>
        <button
          type="button"
          :disabled="busy"
          class="inline-flex h-10 items-center gap-2 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 hover:bg-brand-50 disabled:opacity-60"
          @click="reload"
        >
          <RefreshCw class="h-4 w-4 shrink-0" :class="{ 'animate-spin': busy }" aria-hidden="true" />
          {{ busy ? t('quality.loading') : t('quality.refresh') }}
        </button>
        <nav
          class="flex min-h-10 flex-wrap items-center gap-x-4 gap-y-1 text-sm font-semibold md:ml-auto"
          :aria-label="t('quality.related')"
        >
          <NuxtLink
            v-for="link in [
              { to: '/tinh-trang', label: 'quality.serviceStatus' },
              { to: '/giam-sat', label: 'quality.monitor' },
              { to: '/goi-nghiep-vu', label: 'quality.modules' },
            ]"
            :key="link.to"
            :to="link.to"
            class="inline-flex items-center gap-1 text-brand-700 hover:underline"
          >
            {{ t(link.label) }} <ArrowRight class="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
          </NuxtLink>
        </nav>
      </div>
    </header>
    <p v-for="message in errors" :key="message" role="alert" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">
      {{ t(message) }}
    </p>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">{{ t('quality.process') }}</h2>
      <p class="text-sm text-slate-600">
        {{ t('quality.processLead') }}
      </p>
      <template v-if="process">
        <p class="text-xs text-slate-500">
          {{ t('quality.range', { from: process.from, until: process.until_exclusive }) }}
        </p>
        <div class="grid gap-3 sm:grid-cols-3">
          <div class="rounded-lg bg-slate-50 p-3">{{ t('quality.events', { n: fmt(process.events) }) }}</div>
          <div class="rounded-lg bg-slate-50 p-3">
            {{ t('quality.samples', { n: fmt(process.completed_samples) }) }}
          </div>
          <div class="rounded-lg bg-slate-50 p-3">
            {{ t('quality.meanCycle', { n: fmt(process.mean_cycle_hours) }) }}
          </div>
        </div>
        <p v-if="bottleneck" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">
          {{
            t('quality.bottleneck', {
              source: bottleneck.source,
              target: bottleneck.target,
              hours: fmt(bottleneck.p90_hours),
              n: fmt(bottleneck.count),
            })
          }}
        </p>
        <div class="overflow-x-auto">
          <table class="w-full text-left text-sm">
            <thead>
              <tr class="border-b">
                <th class="p-2">{{ t('quality.edge') }}</th>
                <th class="p-2">{{ t('quality.count') }}</th>
                <th class="p-2">{{ t('quality.meanHours') }}</th>
                <th class="p-2">{{ t('quality.p90Hours') }}</th>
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
        <p v-if="!bottlenecks.length" class="text-sm text-slate-500">{{ t('quality.noEdges') }}</p>
      </template>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">{{ t('quality.workload') }}</h2>
      <p class="text-sm text-slate-600">
        {{ t('quality.workloadLead') }}
      </p>
      <div class="grid gap-3 sm:grid-cols-3">
        <label class="text-sm">
          {{ t('quality.starting') }}
          <input v-model.number="starting" type="number" min="0" class="block w-full rounded border p-2" />
        </label>
        <label class="text-sm">
          {{ t('quality.people') }}
          <input v-model.number="people" type="number" min="0" step="1" class="block w-full rounded border p-2" />
        </label>
        <label class="text-sm">
          {{ t('quality.capacity') }}
          <input v-model.number="capacity" type="number" min="0" class="block w-full rounded border p-2" />
        </label>
      </div>
      <template v-if="forecast && alternate">
        <p class="text-sm">
          {{
            t('quality.forecast', {
              average: fmt(forecast.average),
              throughput: fmt(forecast.throughput),
              mae: fmt(forecast.backtestMae),
            })
          }}
        </p>
        <div class="overflow-x-auto">
          <table class="w-full text-left text-sm">
            <thead>
              <tr class="border-b">
                <th class="p-2">{{ t('quality.day') }}</th>
                <th class="p-2">{{ t('quality.backlog') }}</th>
                <th class="p-2">{{ t('quality.extraStaff') }}</th>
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
      <p v-else class="text-sm text-slate-500">{{ t('quality.needHistory') }}</p>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">{{ t('quality.agents') }}</h2>
      <p class="text-sm text-slate-600">{{ t('quality.agentsLead') }}</p>
      <p v-if="agents" class="text-sm">
        {{
          t('quality.agentSummary', {
            pending: fmt(agents.pending),
            objects: fmt(agents.overlapping_objects),
            proposals: fmt(agents.overlap_proposals),
          })
        }}
      </p>
      <ul v-if="agents?.by_tenant.length" class="space-y-1 text-sm">
        <li v-for="row in agents.by_tenant" :key="row.tenant_code">
          {{
            t('quality.agentTenant', {
              tenant: row.tenant_code,
              objects: fmt(row.overlapping_objects),
              proposals: fmt(row.proposals),
            })
          }}
        </li>
      </ul>
      <NuxtLink to="/tac-tu" class="text-sm font-semibold text-brand-700">{{ t('quality.manageAgents') }}</NuxtLink>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">{{ t('quality.risk') }}</h2>
      <p class="text-sm text-slate-600">{{ t('quality.riskLead') }}</p>
      <ul v-if="risk?.length" class="space-y-2">
        <li v-for="row in risk" :key="row.device_id" class="rounded-lg border p-3 text-sm">
          <b>{{ row.label }} ({{ row.device_id }}) — {{ row.score }}/100</b>
          <p>{{ t('quality.riskRow', { reason: riskReason(row.reason), n: fmt(row.samples) }) }}</p>
        </li>
      </ul>
      <p v-else class="text-sm text-slate-500">{{ t('quality.noDevices') }}</p>
    </section>
    <section class="space-y-3 rounded-xl border bg-white p-4">
      <h2 class="text-lg font-bold">{{ t('quality.evidence') }}</h2>
      <p class="text-sm text-slate-600">
        {{ t('quality.evidenceLead') }}
      </p>
      <label class="block text-sm font-semibold">
        {{ t('quality.report') }}
        <input type="file" accept=".json,application/json" class="block max-w-full" @change="importEvidence" />
      </label>
      <p v-if="evidenceError" role="alert" class="text-sm text-red-700">{{ t(evidenceError) }}</p>
      <template v-if="evidence">
        <p class="break-all text-xs text-slate-600">
          {{
            t('quality.commit', {
              commit: evidence.commit,
              time: new Date(evidence.generated_at).toLocaleString(locale),
            })
          }}
        </p>
        <p class="text-sm">{{ evidence.environment.os }} / {{ evidence.environment.arch }}</p>
        <p v-if="evidence.dirty" class="text-sm text-amber-800">{{ t('quality.dirty') }}</p>
        <ul class="space-y-1 text-sm">
          <li v-for="(check, i) in evidence.checks" :key="i" class="flex justify-between gap-2 border-b py-1">
            <span>{{ check.id }}</span>
            <b>{{ t('quality.check', { status: checkStatus(check.status), duration: fmt(check.duration_ms) }) }}</b>
          </li>
        </ul>
      </template>
    </section>
  </section>
</template>
