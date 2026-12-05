<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<!--
Nguồn và chất lượng dữ liệu của báo cáo (nguyên lý Quản trị dữ liệu): khối governance của api.ops_summary.
Thu gọn mặc định, dòng tóm tắt cho biết số kiểm tra đạt và báo cáo tính trên sổ ghi nhận tới dòng nào; mở ra xem
từng phép kiểm tra, mỗi nhóm số liệu lấy từ đâu (phả hệ), và nguồn của biểu đồ riêng của các gói.
-->
<script setup lang="ts">
import { CheckCircle2, ShieldCheck, ShieldAlert, XCircle } from 'lucide-vue-next'
import type { MessageKey } from '~/locales/vi'

export type Governance = {
  basis: { ledger_seq: number | null; entries: number; ledger_hash: string | null }
  lineage: { metric: string; module: string; source: string; filter: string; rows: number | null }[]
  quality: { code: string; title: string; ok: boolean; detail: string }[]
}
const props = defineProps<{
  governance?: Governance | null
  widgets?: { module: string; rpc: string; title: string }[]
}>()

const passed = computed(() => props.governance?.quality.filter((q) => q.ok).length ?? 0)
const total = computed(() => props.governance?.quality.length ?? 0)
const allOk = computed(() => total.value > 0 && passed.value === total.value)
const shortHash = computed(() => props.governance?.basis.ledger_hash?.slice(0, 12) ?? '')
const { t } = useLang()
// Tiêu đề kiểm tra dịch theo mã; chi tiết (do lõi tính) giữ nguyên văn.
const checkTitle = (q: { code: string; title: string }) => {
  const key = `gov.check.${q.code}` as MessageKey
  const text = t(key)
  return text === key ? q.title : text
}
</script>

<template>
  <details v-if="governance" class="group rounded-xl border border-slate-200 bg-white p-4">
    <summary
      class="flex cursor-pointer list-none flex-wrap [&::-webkit-details-marker]:hidden items-center gap-x-3 gap-y-1"
    >
      <component
        :is="allOk ? ShieldCheck : ShieldAlert"
        :size="21"
        :class="allOk ? 'text-green-600' : 'text-amber-600'"
        aria-hidden="true"
      />
      <span class="font-bold">{{ t('gov.title') }}</span>
      <span
        :class="[
          'rounded-full px-2 py-0.5 text-xs font-bold',
          allOk ? 'bg-green-50 text-green-700' : 'bg-amber-50 text-amber-800',
        ]"
        >{{ t('gov.passed', { passed, total }) }}</span
      >
      <span v-if="governance.basis.ledger_seq" class="text-xs text-slate-500">
        {{ t('gov.basis', { seq: governance.basis.ledger_seq }) }}
        <template v-if="shortHash"
          >{{ t('gov.hash') }}
          <code class="font-mono" :title="governance.basis.ledger_hash || ''">{{ shortHash }}…</code></template
        >
      </span>
      <span class="ml-auto text-xs font-semibold text-brand-700 group-open:hidden">{{ t('gov.details') }}</span>
    </summary>

    <div class="mt-4 grid gap-4 lg:grid-cols-2">
      <section>
        <h4 class="mb-2 text-sm font-bold">{{ t('gov.checks') }}</h4>
        <ul class="space-y-2">
          <li v-for="q in governance.quality" :key="q.code" class="flex gap-2 text-sm">
            <CheckCircle2 v-if="q.ok" :size="17" class="mt-0.5 shrink-0 text-green-600" :aria-label="t('gov.pass')" />
            <XCircle v-else :size="17" class="mt-0.5 shrink-0 text-rose-600" :aria-label="t('gov.fail')" />
            <span class="min-w-0"
              ><b class="font-semibold">{{ checkTitle(q) }}</b
              ><span class="block text-xs text-slate-500">{{ q.detail }}</span></span
            >
          </li>
        </ul>
      </section>
      <section>
        <h4 class="mb-2 text-sm font-bold">{{ t('gov.lineage') }}</h4>
        <ul class="space-y-2 text-sm">
          <li v-for="l in governance.lineage" :key="l.metric">
            <b class="font-semibold">{{ l.metric }}</b>
            <span class="block text-xs text-slate-500"
              >{{ l.module === 'core' ? t('gov.core') : t('gov.module', { name: l.module }) }}: {{ l.source }}.
              {{ l.filter }}<template v-if="l.rows !== null">{{ t('gov.rows', { n: l.rows }) }}</template
              >.</span
            >
          </li>
          <li v-for="w in widgets || []" :key="`${w.module}:${w.rpc}`">
            <b class="font-semibold">{{ w.title }}</b>
            <span class="block text-xs text-slate-500">{{ t('gov.widget', { name: w.module, rpc: w.rpc }) }}</span>
          </li>
        </ul>
      </section>
    </div>
  </details>
</template>
