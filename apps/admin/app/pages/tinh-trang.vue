<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import {
  Archive,
  CircleCheck,
  CircleX,
  Cpu,
  Database,
  HardDrive,
  KeyRound,
  RefreshCw,
  ShieldCheck,
  TriangleAlert,
  Users,
  Workflow,
} from 'lucide-vue-next'
import type { Component } from 'vue'
import type { MessageKey } from '~/locales/vi'

// Kiểm tra từng dịch vụ của lõi qua cổng API, bằng token của quản trị hệ thống.
// Mỗi dịch vụ tự kiểm tra thành phần phía sau (Flowable, kho đối tượng, Keycloak Admin API, mô hình AI).
// Chỉ đọc, không thay đổi dữ liệu.
type State = 'ok' | 'warn' | 'error' | 'checking'
interface Check {
  key: string
  // name, parts: khóa bản dịch (parts chỉ gồm tên phần mềm thì giữ nguyên văn).
  name: string
  parts: string
  icon: Component
  state: State
  ms: number | null
  detail: string
  facts: string[]
}
interface AiStatus {
  ollama: { reachable: boolean; installed: { name: string; sizeMB: number }[]; loaded: string[] }
  models: { chat: { name: string; installed: boolean }; embed: { name: string; installed: boolean } }
  vectors: { chunks?: number; embedded?: number; error?: string } | null
  usage: {
    asks: number
    modelAnswers: number
    averageMs: number | null
    lastError: { where: string; message: string; at: string } | null
  }
  externalApis: boolean
}

const { logout } = useAuth()
const { t, lang } = useLang()

const checks = ref<Check[]>(
  [
    { key: 'identity', name: 'status.name.identity', parts: 'Keycloak', icon: KeyRound },
    { key: 'data', name: 'status.name.data', parts: 'APISIX, PostgREST, PostgreSQL', icon: Database },
    { key: 'workflow', name: 'status.name.workflow', parts: 'status.parts.workflow', icon: Workflow },
    { key: 'files', name: 'status.name.files', parts: 'status.parts.files', icon: HardDrive },
    { key: 'lake', name: 'status.name.lake', parts: 'Parquet, DuckDB, SeaweedFS', icon: Archive },
    { key: 'accounts', name: 'status.name.accounts', parts: 'status.parts.accounts', icon: Users },
    { key: 'ai', name: 'status.name.ai', parts: 'status.parts.ai', icon: Cpu },
    { key: 'ledger', name: 'status.name.ledger', parts: 'status.parts.ledger', icon: ShieldCheck },
  ].map((c) => ({ ...c, state: 'checking' as State, ms: null, detail: t('status.checking'), facts: [] })),
)

const checking = ref(false)
const checkedAt = ref<string | null>(null)
const autoRefresh = ref(true)

const summary = computed(() => {
  const bad = checks.value.filter((c) => c.state === 'error').length
  const warn = checks.value.filter((c) => c.state === 'warn').length
  if (checking.value && !checkedAt.value) return { state: 'checking' as State, text: t('status.summary.checking') }
  if (bad) return { state: 'error' as State, text: t('status.summary.error', { n: bad }) }
  if (warn) return { state: 'warn' as State, text: t('status.summary.warn', { n: warn }) }
  return { state: 'ok' as State, text: t('status.summary.ok') }
})

function set(key: string, value: Partial<Check>) {
  const c = checks.value.find((x) => x.key === key)
  if (c) Object.assign(c, value)
}

// Gọi một đường dẫn qua cổng; trả về dữ liệu, mã HTTP và thời gian phản hồi.
async function probe<T>(path: string, method: 'GET' | 'POST' = 'GET', body?: object) {
  const started = performance.now()
  try {
    const data = await $fetch<T>(`/api/core${path}`, { method, body, timeout: 15000 })
    return { ok: true, status: 200, data, ms: Math.round(performance.now() - started) }
  } catch (e: any) {
    const status = e?.response?.status ?? 0
    if (status === 401) await logout()
    return { ok: false, status, data: e?.data as T | undefined, ms: Math.round(performance.now() - started) }
  }
}
const failure = (status: number) =>
  status === 0
    ? t('status.fail.connect')
    : status === 502 || status === 503 || status === 504
      ? t('status.fail.noReply', { status })
      : t('status.fail.http', { status })

async function checkIdentity() {
  const started = performance.now()
  try {
    const r = await $fetch<{ ok: boolean; ms: number; issuer?: string }>('/api/tinh-trang/dinh-danh')
    set(
      'identity',
      r.ok
        ? {
            state: 'ok',
            ms: r.ms,
            detail: t('status.identity.ok'),
            facts: [t('status.identity.issuer', { issuer: r.issuer ?? '' })],
          }
        : { state: 'error', ms: r.ms, detail: t('status.identity.down'), facts: [] },
    )
  } catch {
    set('identity', {
      state: 'error',
      ms: Math.round(performance.now() - started),
      detail: t('status.identity.unchecked'),
      facts: [],
    })
  }
}

async function checkData() {
  const r = await probe<{ code: string; status: string }[]>('/rest/tenants?select=code,status')
  if (!r.ok || !r.data) return set('data', { state: 'error', ms: r.ms, detail: failure(r.status), facts: [] })
  const locked = r.data.filter((t) => t.status === 'locked').length
  set('data', {
    state: 'ok',
    ms: r.ms,
    detail: t('status.data.ok'),
    facts: [t('status.data.tenants', { n: r.data.length, locked })],
  })
}

async function checkWorkflow() {
  const r = await probe<{ flowable?: { ms: number } }>('/workflow/health')
  set(
    'workflow',
    r.ok
      ? {
          state: 'ok',
          ms: r.ms,
          detail: t('status.workflow.ok'),
          facts: [t('status.replyAfter', { name: 'Flowable', ms: r.data?.flowable?.ms ?? '?' })],
        }
      : {
          state: 'error',
          ms: r.ms,
          detail: r.status === 503 ? t('status.workflow.down') : failure(r.status),
          facts: [],
        },
  )
}

async function checkFiles() {
  const r = await probe<{ storage?: { ok: boolean; ms: number }; antivirus?: { configured: boolean; ok?: boolean } }>(
    '/files/health',
  )
  const avOk = Boolean(r.data?.antivirus?.ok)
  const av = avOk ? t('status.files.avOk') : t('status.files.avDown')
  set(
    'files',
    r.ok
      ? {
          state: avOk ? 'ok' : 'warn',
          ms: r.ms,
          detail: t('status.files.ok'),
          facts: [t('status.replyAfter', { name: 'SeaweedFS', ms: r.data?.storage?.ms ?? '?' }), av],
        }
      : {
          state: 'error',
          ms: r.ms,
          detail: r.status === 503 ? t('status.files.down') : failure(r.status),
          facts: [],
        },
  )
}

async function checkLake() {
  const r = await probe<{ ok: boolean; last_run: number | null; last_error: string | null; exported: number }>(
    '/lake/health',
  )
  const last = r.data?.last_run
    ? new Date(r.data.last_run * 1000).toLocaleTimeString(lang.value === 'en' ? 'en-GB' : 'vi-VN')
    : t('status.lake.never')
  set(
    'lake',
    r.ok
      ? {
          state: r.data?.last_error ? 'warn' : 'ok',
          ms: r.ms,
          detail: r.data?.last_error ? t('status.lake.error', { error: r.data.last_error }) : t('status.lake.ok'),
          facts: [t('status.lake.last', { time: last }), t('status.lake.exported', { n: r.data?.exported ?? 0 })],
        }
      : { state: 'error', ms: r.ms, detail: failure(r.status), facts: [] },
  )
}

async function checkAccounts() {
  const r = await probe<{ keycloakAdmin?: { ms: number } }>('/accounts/health')
  set(
    'accounts',
    r.ok
      ? {
          state: 'ok',
          ms: r.ms,
          detail: t('status.accounts.ok'),
          facts: [t('status.replyAfter', { name: 'Keycloak Admin API', ms: r.data?.keycloakAdmin?.ms ?? '?' })],
        }
      : {
          state: 'error',
          ms: r.ms,
          detail: r.status === 503 ? t('status.accounts.down') : failure(r.status),
          facts: [],
        },
  )
}

async function checkAi() {
  const r = await probe<AiStatus>('/ai/status')
  if (!r.ok || !r.data) return set('ai', { state: 'error', ms: r.ms, detail: failure(r.status), facts: [] })
  const s = r.data
  const facts: string[] = []
  for (const m of [s.models.chat, s.models.embed]) {
    const loaded = s.ollama.loaded.some((n) => n === m.name || n === `${m.name}:latest`)
    const state = m.installed ? (loaded ? t('status.ai.loaded') : t('status.ai.installed')) : t('status.ai.missing')
    facts.push(`${m.name}: ${state}`)
  }
  const chunks = s.vectors?.chunks ?? 0
  const embedded = s.vectors?.embedded ?? 0
  facts.push(t('status.ai.index', { embedded, chunks }))
  if (s.usage.asks)
    facts.push(
      t('status.ai.usage', { asks: s.usage.asks, ms: s.usage.averageMs ?? '?', answers: s.usage.modelAnswers }),
    )
  facts.push(s.externalApis ? t('status.ai.external') : t('status.ai.local'))
  if (s.usage.lastError) facts.push(t('status.ai.lastError', { ...s.usage.lastError }))
  const ready = s.ollama.reachable && s.models.chat.installed && s.models.embed.installed
  set('ai', {
    state: !s.ollama.reachable ? 'error' : ready && embedded === chunks ? 'ok' : 'warn',
    ms: r.ms,
    detail: !s.ollama.reachable
      ? t('status.ai.noOllama')
      : !ready
        ? t('status.ai.notReady')
        : embedded < chunks
          ? t('status.ai.embedding')
          : t('status.ai.ok'),
    facts,
  })
}

async function checkLedger() {
  const r = await probe<{ tenant_code: string; ok: boolean; entries: number; broken_seq: number | null }[]>(
    '/rest/rpc/verify_ledger',
    'POST',
    {},
  )
  if (!r.ok || !r.data) return set('ledger', { state: 'error', ms: r.ms, detail: failure(r.status), facts: [] })
  const broken = r.data.filter((x) => !x.ok)
  const entries = r.data.reduce((n, x) => n + x.entries, 0)
  set(
    'ledger',
    broken.length
      ? {
          state: 'error',
          ms: r.ms,
          detail: t('status.ledger.broken', { n: broken.length }),
          facts: broken.map((x) => t('status.ledger.brokenAt', { code: x.tenant_code, seq: x.broken_seq ?? '?' })),
        }
      : {
          state: 'ok',
          ms: r.ms,
          detail: t('status.ledger.ok'),
          facts: [t('status.ledger.checked', { n: entries, tenants: r.data.length })],
        },
  )
}

async function checkAll() {
  if (checking.value) return
  checking.value = true
  await Promise.all([
    checkIdentity(),
    checkData(),
    checkWorkflow(),
    checkFiles(),
    checkLake(),
    checkAccounts(),
    checkAi(),
    checkLedger(),
  ])
  checkedAt.value = new Date().toISOString()
  checking.value = false
}

let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  checkAll()
  timer = setInterval(() => autoRefresh.value && document.visibilityState === 'visible' && checkAll(), 30000)
})
onBeforeUnmount(() => clearInterval(timer))
// Đổi ngôn ngữ: kiểm tra lại để mô tả hiện theo ngôn ngữ mới.
watch(lang, () => checkAll())

const tone: Record<State, string> = {
  ok: 'border-green-200 bg-green-50 text-green-800',
  warn: 'border-amber-200 bg-amber-50 text-amber-800',
  error: 'border-red-200 bg-red-50 text-red-800',
  checking: 'border-slate-200 bg-slate-50 text-slate-600',
}
const label = (s: State) => t(`status.state.${s}` as MessageKey)
// Tên/thành phần: khóa bản dịch, hoặc nguyên văn nếu chỉ là tên phần mềm.
const tx = (s: string) => (s.startsWith('status.') ? t(s as MessageKey) : s)
</script>

<template>
  <section>
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h1 class="text-2xl font-bold">{{ t('status.title') }}</h1>
        <p class="mt-2 max-w-2xl text-slate-600">
          {{ t('status.lead') }}
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-3">
        <label class="flex items-center gap-2 text-sm text-slate-600">
          <input v-model="autoRefresh" type="checkbox" class="h-4 w-4 accent-brand-700" />
          {{ t('status.auto') }}
        </label>
        <button
          type="button"
          class="inline-flex h-11 items-center gap-2 rounded-md bg-brand-700 px-4 font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
          :disabled="checking"
          @click="checkAll"
        >
          <RefreshCw class="h-4 w-4" :class="checking ? 'animate-spin' : ''" aria-hidden="true" />
          {{ checking ? t('status.checking') : t('status.recheck') }}
        </button>
      </div>
    </div>

    <div
      class="mt-6 flex items-center gap-3 rounded-lg border px-4 py-3 font-semibold"
      :class="tone[summary.state]"
      role="status"
      aria-live="polite"
    >
      <CircleCheck v-if="summary.state === 'ok'" class="h-5 w-5" aria-hidden="true" />
      <TriangleAlert v-else-if="summary.state === 'warn'" class="h-5 w-5" aria-hidden="true" />
      <CircleX v-else-if="summary.state === 'error'" class="h-5 w-5" aria-hidden="true" />
      <RefreshCw v-else class="h-5 w-5 animate-spin" aria-hidden="true" />
      {{ summary.text }}
    </div>

    <div class="mt-4 grid gap-4 md:grid-cols-2 xl:grid-cols-3">
      <article
        v-for="c in checks"
        :key="c.key"
        class="rounded-lg border bg-white p-4"
        :class="c.state === 'error' ? 'border-red-300' : c.state === 'warn' ? 'border-amber-300' : 'border-slate-200'"
      >
        <div class="flex items-start justify-between gap-3">
          <div class="flex items-center gap-3">
            <span class="grid h-10 w-10 place-items-center rounded-md bg-slate-100 text-slate-700">
              <component :is="c.icon" class="h-5 w-5" aria-hidden="true" />
            </span>
            <div>
              <h2 class="font-semibold">{{ tx(c.name) }}</h2>
              <p class="text-xs text-slate-500">{{ tx(c.parts) }}</p>
            </div>
          </div>
          <span class="shrink-0 rounded-full border px-2 py-0.5 text-xs font-semibold" :class="tone[c.state]">
            {{ label(c.state) }}
          </span>
        </div>
        <p class="mt-3 text-sm font-medium text-slate-800">{{ c.detail }}</p>
        <ul v-if="c.facts.length" class="mt-2 space-y-1 text-sm text-slate-600">
          <li v-for="f in c.facts" :key="f">{{ f }}</li>
        </ul>
        <p v-if="c.ms !== null" class="mt-3 text-xs text-slate-500">{{ t('status.responded', { ms: c.ms }) }}</p>
      </article>
    </div>

    <p v-if="checkedAt" class="mt-4 text-sm text-slate-500">
      {{ t('status.lastChecked', { time: formatDateTime(checkedAt) }) }}
    </p>
  </section>
</template>
