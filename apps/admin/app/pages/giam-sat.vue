<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { Activity, ExternalLink, RefreshCw } from 'lucide-vue-next'
const config = useRuntimeConfig()
const { t, lang } = useLang()
const locale = computed(() => (lang.value === 'en' ? 'en-GB' : 'vi-VN'))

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
  return v == null ? '—' : v.toLocaleString(locale.value, { maximumFractionDigits: 2 })
}
// Ô của gói thiết bị (telemetry) và đo máy Linux (node exporter) chỉ hiện khi có số liệu, để trang không đầy dấu —.
const tiles = computed(() => [
  { label: t('mon.tile.up'), value: fmt('up') + ' / ' + fmt('total') },
  { label: t('mon.tile.requests'), value: fmt('requests') },
  { label: t('mon.tile.latency'), value: fmt('latency') },
  { label: t('mon.tile.alerts'), value: fmt('alerts') },
  ...(['hot', 'cold', 'cpu', 'ram'] as const)
    .filter((key) => data.value?.values?.[key] != null)
    .map((key) => ({ label: t(`mon.tile.${key}`), value: fmt(key) })),
])
async function refreshAll() {
  await Promise.all([refresh(), loadEventStats()])
}

let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  void loadEventStats()
  timer = setInterval(() => {
    void refreshAll()
  }, 15000)
})
onBeforeUnmount(() => {
  if (timer) clearInterval(timer)
})
</script>
<template>
  <section class="space-y-5">
    <NuxtLink to="/kiem-dinh-he-thong" class="text-sm font-semibold text-brand-700">{{ t('quality.title') }}</NuxtLink>
    <header class="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 class="text-2xl font-bold text-brand-800">{{ t('mon.title') }}</h1>
        <p class="mt-1 text-sm text-slate-600">
          {{ t('mon.lead') }}
        </p>
      </div>
      <button class="rounded-lg border px-3 py-2 text-sm font-semibold" :disabled="pending" @click="refreshAll()">
        <RefreshCw class="inline h-4 w-4" /> {{ t('common.refresh') }}
      </button>
    </header>
    <section class="rounded-xl border bg-white p-4 space-y-2">
      <h2 class="font-bold">{{ t('mon.events.title') }}</h2>
      <p v-if="eventStatsError" class="text-sm text-slate-600">{{ t('mon.events.loadError') }}</p>
      <dl v-else-if="eventStats" class="grid grid-cols-2 gap-3 sm:grid-cols-5">
        <div
          v-for="metric in [
            { key: 'events', label: t('mon.events.events') },
            { key: 'pending', label: t('mon.events.pending') },
            { key: 'done', label: t('mon.events.done') },
            { key: 'dead', label: t('mon.events.dead') },
            { key: 'cancelled', label: t('mon.events.cancelled') },
          ]"
          :key="metric.key"
        >
          <dt class="text-sm text-slate-600">{{ metric.label }}</dt>
          <dd class="text-xl font-bold">{{ eventStats[metric.key] ?? '—' }}</dd>
        </div>
      </dl>
      <p v-else class="text-sm text-slate-600">{{ t('mon.events.loading') }}</p>
    </section>
    <p v-if="error" role="alert" class="rounded-lg bg-red-50 p-3 text-sm text-red-700">
      {{ t('mon.loadError') }}
    </p>
    <!-- Giám sát là phần tùy chọn (profile monitoring): chưa bật thì chỉ hướng dẫn cách bật, không hiện bảng số trống. -->
    <div v-else-if="data && !data.enabled" class="rounded-xl border bg-white p-5 space-y-3">
      <h2 class="font-bold text-lg"><Activity class="inline h-5 w-5" /> {{ t('mon.offTitle') }}</h2>
      <p class="text-sm text-slate-600">
        {{ t('mon.offLead') }}
      </p>
      <p class="text-sm text-slate-600">{{ t('mon.offHow') }}</p>
      <pre class="overflow-x-auto rounded-lg bg-slate-900 p-3 text-sm text-slate-100">
make secrets          {{ t('mon.offSecrets') }}
make monitoring-up</pre
      >
      <p class="text-sm text-slate-600">
        {{ t('mon.offAfter', { url: grafana || 'http://localhost:3300' }) }}
      </p>
    </div>
    <p v-if="data?.enabled && data.state !== 'available'" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-800">
      {{ t('mon.notReady', { state: data.state ?? '' }) }}
    </p>
    <div v-if="data?.enabled" class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
      <div v-for="item in tiles" :key="item.label" class="rounded-xl border bg-white p-4">
        <p class="text-sm text-slate-600">{{ item.label }}</p>
        <p class="mt-2 text-2xl font-bold text-brand-800">{{ item.value }}</p>
      </div>
    </div>
    <div v-if="data?.enabled" class="rounded-xl border bg-white p-4 space-y-2">
      <h2 class="font-bold">{{ t('mon.services') }}</h2>
      <div v-for="svc in data.services || []" :key="svc.name" class="flex justify-between border-b py-2 text-sm">
        <span>{{ svc.name }}</span
        ><b
          :class="
            svc.state === 'healthy' ? 'text-green-700' : svc.state === 'unhealthy' ? 'text-red-700' : 'text-slate-500'
          "
          >{{
            svc.state === 'healthy'
              ? t('mon.healthy')
              : svc.state === 'unhealthy'
                ? t('mon.unhealthy')
                : t('mon.unknown')
          }}</b
        >
      </div>
      <p class="text-xs text-slate-500">
        {{ t('mon.checkedAt', { time: data.checkedAt ? new Date(data.checkedAt).toLocaleString(locale) : '—' }) }}
      </p>
      <h2 class="font-bold pt-2">{{ t('mon.alerts') }}</h2>
      <p v-if="data.alerts == null" class="text-sm text-slate-500">{{ t('mon.alertsError') }}</p>
      <p v-else-if="!data.alerts.length" class="text-sm">{{ t('mon.noAlerts') }}</p>
      <div v-for="(a, i) in data.alerts || []" :key="i" class="flex flex-wrap justify-between gap-2 text-sm">
        <span>{{ a.name }} {{ a.job }}</span
        ><b>{{ a.severity }}</b>
      </div>
    </div>
    <div v-if="data?.enabled" class="rounded-xl border bg-white p-5 space-y-3">
      <h2 class="font-bold text-lg"><Activity class="inline h-5 w-5" /> Grafana Dashboard</h2>
      <p class="text-sm text-slate-600">
        {{ t('mon.grafanaLead') }}
      </p>
      <a
        v-if="grafana"
        :href="grafana"
        target="_blank"
        rel="noopener noreferrer"
        class="inline-flex gap-2 items-center rounded-lg bg-brand-700 px-4 py-2 font-semibold text-white"
        >{{ t('mon.openGrafana') }} <ExternalLink class="h-4 w-4"
      /></a>
      <p v-else class="text-sm text-slate-500">{{ t('mon.noGrafana') }}</p>
    </div>
    <p v-if="data?.enabled" class="text-xs text-slate-500">
      {{ t('mon.footer') }}
    </p>
  </section>
</template>
