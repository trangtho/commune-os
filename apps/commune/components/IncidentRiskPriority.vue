<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
type Risk = { device_id: string; label: string; score: number; reason: string; samples: number }
const { data, error, pending, refresh } = await useFetch<{ devices: Risk[] }>('/api/iot/risk', {
  key: 'iot-risk-priority',
})
</script>

<template>
  <section class="space-y-3 rounded-xl border bg-white p-4">
    <div class="flex flex-wrap items-center justify-between gap-2">
      <h2 class="font-bold">Thứ tự ưu tiên kiểm tra thiết bị</h2>
      <button type="button" class="btn-outline" :disabled="pending" @click="refresh()">Làm mới</button>
    </div>
    <p class="text-sm text-slate-600">Điểm quy tắc dựa trên ngưỡng, kết nối, xu hướng và sự cố đang mở.</p>
    <p v-if="error" role="alert" class="text-sm text-red-700">Chưa tải được dữ liệu ưu tiên.</p>
    <ul v-else class="space-y-2">
      <li v-for="row in data?.devices || []" :key="row.device_id" class="rounded-lg border p-3 text-sm">
        <b>{{ row.label }} — {{ row.score }}/100</b>
        <p>{{ row.reason || 'Chưa phát hiện dấu hiệu theo quy tắc' }} · {{ row.samples }} mẫu</p>
      </li>
    </ul>
    <NuxtLink to="/tac-tu" class="text-sm font-semibold text-brand-700">Xem và duyệt đề xuất của tác tử</NuxtLink>
  </section>
</template>
