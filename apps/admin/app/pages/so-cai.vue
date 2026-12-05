<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { ShieldAlert, ShieldCheck } from 'lucide-vue-next'

// Sổ ghi nhận của lõi: mỗi thao tác (trên hồ sơ, đơn, tệp đính kèm... của mọi gói) là 1 dòng, nối với dòng trước bằng mã băm.
// Trang này gọi API lõi:
//   POST /rest/rpc/verify_ledger   kiểm tra chuỗi của từng đơn vị
//   GET  /rest/ledger              các dòng mới nhất
//   GET  /workflow/ledger/signatures   mốc đầu chuỗi đã ký số Ed25519 (khóa nằm ngoài cơ sở dữ liệu)
//   POST /workflow/ledger/sign         ký ngay đầu chuỗi mới
interface VerifyRow {
  tenant_code: string
  entries: number
  ok: boolean
  broken_seq: number | null
  reason: string | null
}
interface LedgerRow {
  seq: number
  tenant_code: string
  ref_id: string
  action: string
  actor: string
  created_at: string
  hash: string
}

const { t } = useLang()
// Tên thao tác do lõi và từng gói tự dịch (mục "i18n" của gói, khóa ledger.<thao tác>); mã lạ hiện nguyên văn.
const { ledgerAction: actionLabel } = useCoreI18n()

const { api } = useApi()
// Hiện tên đơn vị thay cho mã (mã vẫn ghi kèm để đối chiếu).
const { tenants, load: loadTenants } = useTenants()
const tenantName = (code: string) => tenants.value.find((x) => x.code === code)?.name ?? code
const results = ref<VerifyRow[]>([])
const rows = ref<LedgerRow[]>([])
const loading = ref(false)
const error = ref<string | null>(null)
const checkedAt = ref<string | null>(null)
interface SignatureRow {
  tenant_code: string
  seq: number
  signed_at: string
  own_key: boolean
  signature_ok: boolean
  chain_ok: boolean
  ok: boolean
}
const signatures = ref<{ key_id: string; algorithm: string; tenants: SignatureRow[] } | null>(null)
const signError = ref<string | null>(null)
const signing = ref(false)

async function loadSignatures() {
  signError.value = null
  try {
    signatures.value = await api('/workflow/ledger/signatures')
  } catch (e) {
    signError.value = (e as Error).message
  }
}
async function signNow() {
  signing.value = true
  try {
    await api('/workflow/ledger/sign', { method: 'POST', body: {} })
    await loadSignatures()
  } catch (e) {
    signError.value = (e as Error).message
  } finally {
    signing.value = false
  }
}
const signatureProblem = (r: SignatureRow) =>
  !r.own_key
    ? t('ledger.problem.foreignKey')
    : !r.signature_ok
      ? t('ledger.problem.badSignature')
      : t('ledger.problem.rewritten')

async function check() {
  loading.value = true
  error.value = null
  try {
    results.value = await api<VerifyRow[]>('/rpc/verify_ledger', {
      method: 'POST',
      body: {},
    })
    rows.value = await api<LedgerRow[]>('/ledger?order=seq.desc&limit=30')
    checkedAt.value = new Date().toISOString()
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  check()
  loadSignatures()
  if (!tenants.value.length) loadTenants()
})
</script>

<template>
  <section>
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h1 class="text-2xl font-bold">{{ t('ledger.title') }}</h1>
        <p class="mt-2 max-w-2xl text-slate-600">
          {{ t('ledger.lead') }}
        </p>
      </div>
      <button
        type="button"
        class="inline-flex h-11 items-center gap-2 rounded-md bg-brand-700 px-4 font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
        :disabled="loading"
        @click="check"
      >
        {{ loading ? t('status.checking') : t('status.recheck') }}
      </button>
    </div>

    <p v-if="error" role="alert" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
      {{ error }}
    </p>

    <div class="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
      <div
        v-for="r in results"
        :key="r.tenant_code"
        class="rounded-lg border bg-white p-4"
        :class="r.ok ? 'border-slate-200' : 'border-red-300'"
      >
        <div class="flex items-center gap-2">
          <ShieldCheck v-if="r.ok" class="h-5 w-5 text-green-700" aria-hidden="true" />
          <ShieldAlert v-else class="h-5 w-5 text-red-700" aria-hidden="true" />
          <span class="font-semibold">{{ tenantName(r.tenant_code) }}</span>
        </div>
        <p v-if="r.ok" class="mt-2 text-sm text-green-800">{{ t('ledger.intact', { n: r.entries }) }}</p>
        <p v-else class="mt-2 text-sm font-medium text-red-700">
          {{ t('ledger.broken', { seq: r.broken_seq ?? '?', reason: r.reason ?? '' }) }}
        </p>
      </div>
    </div>
    <p v-if="checkedAt" class="mt-3 text-sm text-slate-500">
      {{ t('ledger.checkedAt', { time: formatDateTime(checkedAt) }) }}
    </p>

    <div class="mt-8 flex flex-wrap items-end justify-between gap-3">
      <div>
        <h2 class="text-lg font-semibold">{{ t('ledger.signatures') }}</h2>
        <p class="mt-1 max-w-2xl text-sm text-slate-600">
          {{ t('ledger.signLead', { alg: signatures?.algorithm || 'Ed25519' }) }}
        </p>
      </div>
      <button
        type="button"
        class="inline-flex h-10 items-center gap-2 rounded-md border border-brand-700 px-4 text-sm font-semibold text-brand-700 hover:bg-brand-50 disabled:opacity-60"
        :disabled="signing"
        @click="signNow"
      >
        {{ signing ? t('ledger.signing') : t('ledger.signNow') }}
      </button>
    </div>
    <p v-if="signError" role="alert" class="mt-3 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
      {{ signError }}
    </p>
    <p v-else-if="signatures && !signatures.tenants.length" class="mt-3 text-sm text-slate-600">
      {{ t('ledger.noSignatures') }}
    </p>
    <div v-else-if="signatures" class="mt-3 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
      <div
        v-for="r in signatures.tenants"
        :key="r.tenant_code"
        class="rounded-lg border bg-white p-4"
        :class="r.ok ? 'border-slate-200' : 'border-red-300'"
      >
        <div class="flex items-center gap-2">
          <ShieldCheck v-if="r.ok" class="h-5 w-5 text-green-700" aria-hidden="true" />
          <ShieldAlert v-else class="h-5 w-5 text-red-700" aria-hidden="true" />
          <span class="font-semibold">{{ tenantName(r.tenant_code) }}</span>
        </div>
        <p v-if="r.ok" class="mt-2 text-sm text-green-800">
          {{ t('ledger.signOk', { seq: r.seq, time: formatDateTime(r.signed_at) }) }}
        </p>
        <p v-else class="mt-2 text-sm font-medium text-red-700">
          {{ t('ledger.signBad', { seq: r.seq, problem: signatureProblem(r) }) }}
        </p>
      </div>
    </div>

    <h2 class="mt-8 text-lg font-semibold">{{ t('ledger.latest') }}</h2>
    <div class="mt-3 overflow-x-auto rounded-lg border border-slate-200 bg-white">
      <table class="w-full min-w-[960px] whitespace-nowrap text-left text-sm">
        <thead class="border-b border-slate-200 bg-slate-50 text-slate-600">
          <tr>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colSeq') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colTenant') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colRef') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colAction') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colActor') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colTime') }}</th>
            <th scope="col" class="px-4 py-3 font-semibold">{{ t('ledger.colHash') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="row in rows" :key="row.seq" class="border-b border-slate-100 last:border-0">
            <td class="px-4 py-3">{{ row.seq }}</td>
            <td class="px-4 py-3">{{ tenantName(row.tenant_code) }}</td>
            <td class="px-4 py-3 font-mono">{{ row.ref_id }}</td>
            <td class="px-4 py-3">{{ actionLabel(row.action) }}</td>
            <td class="px-4 py-3">{{ row.actor }}</td>
            <td class="px-4 py-3 text-slate-600">
              {{ formatDateTime(row.created_at) }}
            </td>
            <td class="px-4 py-3 font-mono text-slate-500" :title="row.hash">{{ row.hash.slice(0, 12) }}…</td>
          </tr>
          <tr v-if="rows.length === 0">
            <td colspan="7" class="px-4 py-8 text-center text-slate-500">
              {{ loading ? t('common.loading') : t('ledger.empty') }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="mt-3 text-sm text-slate-500">
      {{ t('ledger.privacy') }}
    </p>
  </section>
</template>
