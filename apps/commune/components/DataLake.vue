<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<!--
Lịch sử dài hạn từ hồ dữ liệu (nguyên lý Phân tách theo vòng đời dữ liệu): số liệu 12 tháng đọc từ tệp Parquet trong kho
S3 của lõi (GET /api/ho-du-lieu → /lake), không truy vấn cơ sở dữ liệu nghiệp vụ. Hiện theo tháng và theo loại bước.
-->
<script setup lang="ts">
import { Archive } from 'lucide-vue-next'

type Lake = {
  available: boolean
  title: string | null
  datasets: { name: string; title: string; partitions: number; rows: number; first_day: string; last_day: string }[]
  analysis: {
    rows: number
    partitions: number
    verified_sha256: number
    daily: { day: string; rows: number }[]
    by_dimension: { value: string; rows: number }[]
  } | null
}
const { data } = await useFetch<Lake>('/api/ho-du-lieu', { key: 'staff-lake', lazy: true, server: false })

const EVENTS: Record<string, string> = {
  document_upload: 'Tải giấy tờ',
  assigned: 'Giao cán bộ xử lý',
  citizen_request: 'Người dân gửi yêu cầu',
  handoff_claimed: 'Nhận hồ sơ tại quầy',
  reapplied_from: 'Nộp lại từ hồ sơ cũ',
}
const label = (v: string) => EVENTS[v] ?? statusLabel(v)

const months = computed(() => {
  const m = new Map<string, number>()
  for (const d of data.value?.analysis?.daily ?? []) m.set(d.day.slice(0, 7), (m.get(d.day.slice(0, 7)) ?? 0) + d.rows)
  return [...m.entries()].map(([k, v]) => ({ label: `Tháng ${Number(k.slice(5))}/${k.slice(0, 4)}`, value: v }))
})
const kinds = computed(() =>
  (data.value?.analysis?.by_dimension ?? []).slice(0, 8).map((x) => ({ label: label(x.value), value: x.rows })),
)
const totals = computed(() => {
  const ds = data.value?.datasets ?? []
  return {
    partitions: ds.reduce((s, d) => s + d.partitions, 0),
    rows: ds.reduce((s, d) => s + d.rows, 0),
    first: ds.map((d) => d.first_day).sort()[0],
    last: ds
      .map((d) => d.last_day)
      .sort()
      .at(-1),
  }
})
</script>

<template>
  <section v-if="data?.available && data.datasets.length" class="panel p-5">
    <div class="mb-3 flex flex-wrap items-baseline justify-between gap-2">
      <h3 class="section-label !mb-0"><Archive :size="21" class="text-brand-600" />Lịch sử dài hạn từ hồ dữ liệu</h3>
      <p class="text-xs text-muted">
        {{ formatNumber(totals.rows) }} dòng trong {{ formatNumber(totals.partitions) }} tệp Parquet, từ
        {{ formatDay(totals.first) }} đến {{ formatDay(totals.last) }} · phân tích đã kiểm SHA-256
        {{ data.analysis?.verified_sha256 ?? 0 }}/{{ data.analysis?.partitions ?? 0 }} tệp
      </p>
    </div>
    <p class="mb-4 text-sm text-muted">
      Dữ liệu của các ngày đã khép sổ được lõi tự chép sang kho lưu trữ dạng Parquet; phân tích dưới đây đọc từ kho đó,
      không tải cơ sở dữ liệu nghiệp vụ. Tập dữ liệu: {{ data.title }}.
    </p>
    <div class="grid gap-4 lg:grid-cols-2">
      <div>
        <h4 class="mb-2 text-sm font-bold">Theo tháng (12 tháng gần nhất)</h4>
        <OpsBarList :items="months" color="#0f766e" empty="Chưa có tháng nào trong hồ dữ liệu." />
      </div>
      <div>
        <h4 class="mb-2 text-sm font-bold">Theo loại bước</h4>
        <OpsBarList :items="kinds" color="#2563eb" empty="Chưa có dữ liệu." />
      </div>
    </div>
  </section>
</template>
