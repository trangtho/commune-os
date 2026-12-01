<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0

Danh sách thanh ngang cho Trung tâm điều hành: [{ label, value, to? }]; đơn vị "%" thì thanh so với 100.
Mục có "to" là liên kết (ví dụ mở danh sách hồ sơ đúng trạng thái).
Bản gốc ở packages/ui/BarList.vue; packages/sync-shared.mjs chép sang các ứng dụng.
-->
<script setup lang="ts">
import { resolveComponent } from 'vue'
import { barPercents, formatNumber } from '~/utils/ops-chart'

const props = withDefaults(
  defineProps<{
    items: { label: string; value: number; to?: string }[]
    unit?: string
    color?: string
    empty?: string
  }>(),
  { unit: '', color: '#2563eb', empty: 'Chưa có số liệu trong khoảng thời gian này.' },
)

const NuxtLink = resolveComponent('NuxtLink')
const widths = computed(() =>
  barPercents(
    props.items.map((i) => Number(i.value)),
    props.unit,
  ),
)
const shown = (v: number) =>
  `${formatNumber(v, props.unit === '%' ? 1 : 0)}${props.unit === '%' ? '%' : props.unit ? ` ${props.unit}` : ''}`
</script>

<template>
  <p v-if="!items.length" class="py-6 text-center text-sm text-slate-500">{{ empty }}</p>
  <ul v-else class="space-y-2.5">
    <li v-for="(item, i) in items" :key="`${item.label}-${i}`">
      <component
        :is="item.to ? NuxtLink : 'div'"
        :to="item.to"
        :class="[
          'block rounded-lg',
          item.to
            ? 'group -mx-1.5 px-1.5 py-1 hover:bg-slate-50 focus-visible:outline focus-visible:outline-2 focus-visible:outline-blue-500'
            : '',
        ]"
      >
        <div class="mb-1 flex items-baseline justify-between gap-3 text-sm">
          <span
            class="min-w-0 break-words font-semibold text-slate-700"
            :class="item.to ? 'group-hover:underline' : ''"
            >{{ item.label }}</span
          >
          <span class="shrink-0 font-bold tabular-nums text-slate-900">{{ shown(item.value) }}</span>
        </div>
        <div class="h-2 overflow-hidden rounded-full bg-slate-100" aria-hidden="true">
          <div
            class="h-full rounded-full transition-[width] duration-500"
            :style="{ width: `${widths[i]}%`, background: color }"
          />
        </div>
      </component>
    </li>
  </ul>
</template>
