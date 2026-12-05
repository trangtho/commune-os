<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
// Trang tổng quan: số đơn vị, gói nghiệp vụ, tình trạng sổ ghi nhận của từng đơn vị, lối tắt tới việc thường làm.
// Chỉ đọc qua API lõi (cổng APISIX): GET /rest/tenants, /rest/modules, /rest/tenant_modules, POST /rest/rpc/verify_ledger;
// có gói xã thì đọc thêm GET /rest/procedures. Hoạt động toàn hệ thống: POST /rest/rpc/ops_summary (quản trị hệ thống
// thấy số bước đã ghi sổ của mọi đơn vị, không thấy dữ liệu nghiệp vụ của đơn vị).
import { Activity, ArrowRight, Building2, Package, ShieldAlert, ShieldCheck } from 'lucide-vue-next'
import type { Tenant } from '~/types'
import type { DailyPoint } from '~/utils/ops-chart'
import type { Governance } from '~/components/DataGovernance.vue'

interface VerifyRow {
  tenant_code: string
  entries: number
  ok: boolean
  broken_seq: number | null
}
interface OpsTenant {
  tenant_code: string
  name: string
  status: string
  new: number
  finished: number
  events: number
  last_at: string | null
}
interface OpsSummary {
  days: number
  totals: { new: number; finished: number; events: number }
  daily: DailyPoint[]
  tenants: OpsTenant[] | null
  governance?: Governance
}

const { api } = useApi()
const { t } = useLang()
const tr = t
const { modules, load: loadModules, modulesOf, has, xaInstalled } = useModules()
const tenants = ref<Tenant[]>([])
const procedureCount = ref<number | null>(null)
const ledger = ref<VerifyRow[]>([])
const error = ref<string | null>(null)
const loading = ref(true)
const ops = ref<OpsSummary | null>(null)
const opsError = ref<string | null>(null)
const opsTenants = computed(() =>
  (ops.value?.tenants ?? [])
    .filter((t) => t.events > 0)
    .map((t) => ({ label: t.name, value: t.events, to: `/xa/${t.tenant_code}` })),
)

const activeCount = computed(() => tenants.value.filter((t) => t.status === 'active').length)
const entryCount = computed(() => ledger.value.reduce((n, r) => n + (r.entries || 0), 0))
const broken = computed(() => ledger.value.filter((r) => !r.ok))
const tenantName = (code: string) => tenants.value.find((t) => t.code === code)?.name ?? code

onMounted(async () => {
  // Số liệu điều hành lỗi không làm hỏng phần còn lại của trang.
  api<OpsSummary>('/rpc/ops_summary', { method: 'POST', body: { p_days: 30 } })
    .then((r) => {
      ops.value = r
    })
    .catch((e) => {
      opsError.value = (e as Error).message
    })
  try {
    const [t, l] = await Promise.all([
      api<Tenant[]>('/tenants'),
      api<VerifyRow[]>('/rpc/verify_ledger', { method: 'POST', body: {} }),
      loadModules(),
    ])
    tenants.value = t
    ledger.value = l
    if (xaInstalled.value) procedureCount.value = (await api<{ id: string }[]>('/procedures?select=id')).length
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    loading.value = false
  }
})
</script>

<template>
  <section class="space-y-6">
    <div>
      <h1 class="text-2xl font-bold">{{ t('overview.title') }}</h1>
      <p class="mt-1 text-slate-600">{{ t('overview.lead') }}</p>
    </div>

    <p v-if="error" role="alert" class="rounded-lg bg-red-50 px-3 py-2 text-sm font-medium text-red-700">{{ error }}</p>

    <div class="grid gap-3 sm:grid-cols-3">
      <NuxtLink
        to="/xa"
        class="flex items-center gap-3 rounded-xl border border-slate-200 bg-white p-4 transition hover:border-brand-300 hover:shadow-md"
      >
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-brand-50 text-brand-700"
          ><Building2 class="h-[22px] w-[22px]" aria-hidden="true"
        /></span>
        <span
          ><span class="block text-2xl font-bold"
            >{{ loading ? '…' : activeCount
            }}<small class="text-base font-medium text-slate-600"> / {{ tenants.length }}</small></span
          ><span class="block text-sm text-slate-600">{{ t('overview.activeTenants') }}</span></span
        >
      </NuxtLink>
      <NuxtLink
        v-if="xaInstalled"
        to="/thu-tuc"
        class="flex items-center gap-3 rounded-xl border border-slate-200 bg-white p-4 transition hover:border-brand-300 hover:shadow-md"
      >
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-brand-50 text-brand-700"
          ><Package class="h-[22px] w-[22px]" aria-hidden="true"
        /></span>
        <span
          ><span class="block text-2xl font-bold">{{ procedureCount ?? '…' }}</span
          ><span class="block text-sm text-slate-600">{{ t('overview.procedures') }}</span></span
        >
      </NuxtLink>
      <NuxtLink
        v-else
        to="/xa"
        class="flex items-center gap-3 rounded-xl border border-slate-200 bg-white p-4 transition hover:border-brand-300 hover:shadow-md"
      >
        <span class="grid h-11 w-11 place-items-center rounded-xl bg-brand-50 text-brand-700"
          ><Package class="h-[22px] w-[22px]" aria-hidden="true"
        /></span>
        <span
          ><span class="block text-2xl font-bold">{{ modules.length }}</span
          ><span class="block text-sm text-slate-600">{{ t('overview.installedModules') }}</span></span
        >
      </NuxtLink>
      <NuxtLink
        to="/so-cai"
        class="flex items-center gap-3 rounded-xl border bg-white p-4 transition hover:shadow-md"
        :class="broken.length ? 'border-red-300' : 'border-slate-200 hover:border-brand-300'"
      >
        <span
          class="grid h-11 w-11 place-items-center rounded-xl"
          :class="broken.length ? 'bg-red-50 text-red-700' : 'bg-green-50 text-green-700'"
        >
          <ShieldAlert v-if="broken.length" class="h-[22px] w-[22px]" aria-hidden="true" /><ShieldCheck
            v-else
            class="h-[22px] w-[22px]"
            aria-hidden="true"
          />
        </span>
        <span
          ><span class="block text-2xl font-bold">{{
            loading
              ? '…'
              : broken.length
                ? t('overview.ledgerBrokenCount', { n: broken.length })
                : t('overview.ledgerIntact')
          }}</span
          ><span class="block text-sm text-slate-600">{{
            broken.length ? t('overview.ledgerBroken') : t('overview.ledgerRows', { n: entryCount })
          }}</span></span
        >
      </NuxtLink>
    </div>

    <section class="rounded-xl border border-slate-200 bg-white p-4" aria-labelledby="ops-title">
      <div class="mb-3 flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="ops-title" class="font-bold">{{ t('overview.activity') }}</h2>
        <p v-if="ops" class="text-sm text-slate-600">
          {{
            t('overview.activityTotals', {
              new: formatNumber(ops.totals.new),
              finished: formatNumber(ops.totals.finished),
              events: formatNumber(ops.totals.events),
            })
          }}
        </p>
      </div>
      <p v-if="opsError" role="alert" class="text-sm text-red-700">
        {{ t('overview.activityError', { error: opsError }) }}
      </p>
      <div v-else-if="ops" class="grid gap-6 lg:grid-cols-3">
        <div class="lg:col-span-2">
          <OpsTrendChart
            :daily="ops.daily"
            :new-label="t('chart.new')"
            :finished-label="t('chart.finished')"
            :day-label="t('chart.day')"
            :caption="t('chart.caption')"
          />
        </div>
        <div>
          <h3 class="mb-2 text-sm font-semibold text-slate-700">{{ t('overview.topTenants') }}</h3>
          <OpsBarList :items="opsTenants.slice(0, 8)" color="#0f766e" :empty="t('overview.noActivity')" />
        </div>
      </div>
      <p v-else class="text-sm text-slate-500">{{ t('common.loading') }}</p>
    </section>

    <DataGovernance :governance="ops?.governance" />

    <div class="overflow-hidden rounded-xl border border-slate-200 bg-white">
      <div class="flex items-center justify-between border-b border-slate-100 px-4 py-3">
        <h2 class="font-bold">{{ t('overview.tenants') }}</h2>
        <NuxtLink to="/xa" class="inline-flex items-center gap-1 text-sm font-semibold text-brand-700 hover:underline"
          >{{ t('overview.manageTenants') }} <ArrowRight class="h-4 w-4" aria-hidden="true"
        /></NuxtLink>
      </div>
      <ul class="divide-y divide-slate-100">
        <li v-for="t in tenants" :key="t.code">
          <NuxtLink
            :to="`/xa/${t.code}`"
            class="flex flex-wrap items-center gap-x-4 gap-y-1 px-4 py-3 hover:bg-brand-50/60"
          >
            <span class="min-w-0 flex-1"
              ><span class="block font-semibold">{{ t.name }}</span
              ><span class="block text-sm text-slate-600"
                >{{ tr('common.code') }} {{ t.code }} · {{ tr('common.modules') }}
                {{
                  modulesOf(t.code)
                    .map((m) => m.module)
                    .join(', ') || tr('common.none')
                }}<template v-if="has(t.code, 'xa')">
                  · {{ tr('overview.dossiers', { n: t.dossier_count ?? 0 }) }}</template
                ></span
              ></span
            >
            <span
              class="rounded-full px-2.5 py-0.5 text-xs font-semibold"
              :class="t.status === 'active' ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-700'"
              >{{ t.status === 'active' ? tr('common.active') : tr('common.locked') }}</span
            >
            <span
              v-if="ledger.find((r) => r.tenant_code === t.code && !r.ok)"
              class="rounded-full bg-red-100 px-2.5 py-0.5 text-xs font-semibold text-red-700"
              >{{ tr('overview.ledgerAltered') }}</span
            >
          </NuxtLink>
        </li>
        <li v-if="!loading && !tenants.length" class="px-4 py-6 text-center text-slate-600">
          {{ t('overview.noTenants') }}
        </li>
      </ul>
    </div>

    <p v-if="broken.length" class="rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800">
      {{ t('overview.brokenNote', { names: broken.map((r) => tenantName(r.tenant_code)).join(', ') }) }}
      <NuxtLink to="/so-cai" class="font-semibold underline">{{ t('overview.brokenNoteLink') }}</NuxtLink>
      {{ t('overview.brokenNoteEnd') }}
    </p>

    <NuxtLink
      to="/tinh-trang"
      class="inline-flex items-center gap-2 text-sm font-semibold text-brand-700 hover:underline"
    >
      <Activity class="h-4 w-4" aria-hidden="true" /> {{ t('overview.serviceStatus') }}
    </NuxtLink>
  </section>
</template>
