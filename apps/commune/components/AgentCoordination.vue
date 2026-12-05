<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
type Group = { ref_id: string; proposals: number; oldest: string; action_variants: number }
const emit = defineEmits<{ review: [refId: string] }>()
const { data, error, pending, refresh } = await useFetch<{ overlapping_objects: number; review_groups: Group[] }>(
  '/api/analysis/agents',
  { key: 'agent-coordination' },
)
</script>

<template>
  <section class="space-y-2 rounded-lg border bg-white p-4">
    <div class="flex flex-wrap items-center justify-between gap-2">
      <h3 class="font-bold">Rà soát đề xuất chồng lấn</h3>
      <button type="button" class="btn-outline" :disabled="pending" @click="refresh()">Làm mới</button>
    </div>
    <p class="text-sm text-slate-600">Cùng mã đối tượng có nhiều đề xuất; lãnh đạo quyết định, không tự động duyệt.</p>
    <p v-if="error" role="alert" class="text-sm text-red-700">Chưa đọc được hàng đợi điều phối.</p>
    <template v-else-if="data">
      <p class="text-sm">{{ data.overlapping_objects }} đối tượng cần rà soát.</p>
      <ul class="space-y-1 text-sm">
        <li v-for="group in data.review_groups" :key="group.ref_id" class="flex flex-wrap items-center gap-2">
          <span
            >{{ group.ref_id }} · {{ group.proposals }} đề xuất · {{ group.action_variants }} nội dung khác nhau</span
          >
          <button type="button" class="text-brand-700 underline" @click="emit('review', group.ref_id)">Rà soát</button>
        </li>
      </ul>
      <button type="button" class="text-sm text-brand-700 underline" @click="emit('review', '')">Bỏ lọc</button>
    </template>
  </section>
</template>
