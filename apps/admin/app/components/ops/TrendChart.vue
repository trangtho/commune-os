<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0

Biểu đồ xu hướng theo ngày của Trung tâm điều hành: đối tượng mới (đường + vùng tô) và đã xong (đường nét đứt).
SVG thuần, co giãn theo khung; rê chuột hoặc chạm vào một ngày để xem số; có bảng số liệu cho trình đọc màn hình.
Bản gốc ở packages/ui/TrendChart.vue; packages/sync-shared.mjs chép sang các ứng dụng.
-->
<script setup lang="ts">
import { onBeforeUnmount, onMounted, useId } from 'vue'
import { buildTrend, formatDay, formatNumber, type DailyPoint } from '~/utils/ops-chart'

const props = withDefaults(
  defineProps<{
    daily: DailyPoint[]
    newLabel?: string
    finishedLabel?: string
    newColor?: string
    finishedColor?: string
    // Chữ cho ứng dụng nhiều ngôn ngữ; mặc định tiếng Việt.
    dayLabel?: string
    caption?: string
  }>(),
  { newLabel: 'Mới', finishedLabel: 'Đã xong', newColor: '#2563eb', finishedColor: '#16a34a', dayLabel: 'Ngày' },
)
const captionText = computed(() => props.caption || `${props.newLabel} và ${props.finishedLabel} theo ngày`)

// Vẽ đúng bằng bề rộng khung (đo bằng ResizeObserver) để chữ trên trục luôn cỡ thật, kể cả trên điện thoại.
const box = ref<HTMLElement | null>(null)
const width = ref(960)
let observer: ResizeObserver | null = null
onMounted(() => {
  if (!box.value || typeof ResizeObserver === 'undefined') return
  observer = new ResizeObserver(([e]) => {
    if (e.contentRect.width > 0) width.value = Math.max(280, Math.round(e.contentRect.width))
  })
  observer.observe(box.value)
})
onBeforeUnmount(() => observer?.disconnect())
const trend = computed(() => buildTrend(props.daily || [], width.value, width.value < 520 ? 200 : 260))
const active = ref<number | null>(null)
const point = computed(() => (active.value === null ? null : (trend.value.points[active.value] ?? null)))
// Mã ổn định giữa máy chủ và trình duyệt (Vue useId), để vùng tô tham chiếu đúng gradient sau khi hydrate.
const gradient = `trend-fill-${useId()}`
const slot = computed(() => {
  const p = trend.value.points
  return p.length > 1 ? p[1].x - p[0].x : trend.value.plot.right - trend.value.plot.left
})
const tipLeft = computed(() => (point.value ? `${(point.value.x / trend.value.width) * 100}%` : '0'))
</script>

<template>
  <div ref="box" class="relative">
    <div class="mb-2 flex flex-wrap items-center gap-4 text-xs font-semibold text-slate-600">
      <span class="inline-flex items-center gap-1.5"
        ><span class="h-2.5 w-2.5 rounded-full" :style="{ background: newColor }" />{{ newLabel }}</span
      >
      <span class="inline-flex items-center gap-1.5"
        ><span class="h-0.5 w-4 border-t-2 border-dashed" :style="{ borderColor: finishedColor }" />{{
          finishedLabel
        }}</span
      >
    </div>
    <svg
      :viewBox="`0 0 ${trend.width} ${trend.height}`"
      class="h-auto w-full touch-none select-none"
      role="img"
      :aria-label="captionText"
      @mouseleave="active = null"
    >
      <defs>
        <linearGradient :id="gradient" x1="0" x2="0" y1="0" y2="1">
          <stop offset="0%" :stop-color="newColor" stop-opacity="0.22" />
          <stop offset="100%" :stop-color="newColor" stop-opacity="0" />
        </linearGradient>
      </defs>
      <g class="text-slate-400" font-size="11" fill="currentColor">
        <g v-for="t in trend.ticks" :key="`t${t.value}`">
          <line :x1="trend.plot.left" :x2="trend.plot.right" :y1="t.y" :y2="t.y" stroke="#e2e8f0" stroke-width="1" />
          <text :x="trend.plot.left - 8" :y="t.y + 4" text-anchor="end">{{ formatNumber(t.value) }}</text>
        </g>
        <text
          v-for="(l, i) in trend.labels"
          :key="`l${l.x}`"
          :x="l.x"
          :y="trend.height - 8"
          :text-anchor="
            trend.labels.length > 1 && i === 0
              ? 'start'
              : trend.labels.length > 1 && i === trend.labels.length - 1
                ? 'end'
                : 'middle'
          "
        >
          {{ l.text }}
        </text>
      </g>
      <path v-if="trend.newArea" :d="trend.newArea" :fill="`url(#${gradient})`" />
      <path
        v-if="trend.newLine"
        :d="trend.newLine"
        fill="none"
        :stroke="newColor"
        stroke-width="2.5"
        stroke-linejoin="round"
        stroke-linecap="round"
      />
      <path
        v-if="trend.finishedLine"
        :d="trend.finishedLine"
        fill="none"
        :stroke="finishedColor"
        stroke-width="2"
        stroke-dasharray="5 4"
        stroke-linejoin="round"
      />
      <g v-if="point">
        <line
          :x1="point.x"
          :x2="point.x"
          :y1="trend.plot.top"
          :y2="trend.plot.bottom"
          stroke="#94a3b8"
          stroke-dasharray="3 3"
        />
        <circle :cx="point.x" :cy="point.yNew" r="4.5" :fill="newColor" stroke="#fff" stroke-width="2" />
        <circle :cx="point.x" :cy="point.yFinished" r="4" :fill="finishedColor" stroke="#fff" stroke-width="2" />
      </g>
      <rect
        v-for="(p, i) in trend.points"
        :key="`h${p.day}`"
        :x="p.x - slot / 2"
        :y="trend.plot.top"
        :width="slot"
        :height="trend.plot.bottom - trend.plot.top"
        fill="transparent"
        @mouseenter="active = i"
        @touchstart.passive="active = i"
      />
    </svg>
    <div
      v-if="point"
      class="pointer-events-none absolute top-8 z-10 -translate-x-1/2 rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs shadow-lg"
      :style="{ left: tipLeft }"
      role="status"
    >
      <p class="font-bold text-slate-800">{{ dayLabel }} {{ formatDay(point.day) }}</p>
      <p :style="{ color: newColor }">
        {{ newLabel }}: <b>{{ formatNumber(point.new) }}</b>
      </p>
      <p :style="{ color: finishedColor }">
        {{ finishedLabel }}: <b>{{ formatNumber(point.finished) }}</b>
      </p>
    </div>
    <table class="sr-only">
      <caption>
        {{
          captionText
        }}
      </caption>
      <thead>
        <tr>
          <th>{{ dayLabel }}</th>
          <th>{{ newLabel }}</th>
          <th>{{ finishedLabel }}</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="p in trend.points" :key="`r${p.day}`">
          <td>{{ formatDay(p.day) }}</td>
          <td>{{ p.new }}</td>
          <td>{{ p.finished }}</td>
        </tr>
      </tbody>
    </table>
  </div>
</template>
