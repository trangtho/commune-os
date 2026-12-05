<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<!-- Nút chuyển ngôn ngữ Việt / Anh; nhãn mỗi nút ghi bằng chính ngôn ngữ đó. -->
<script setup lang="ts">
import { Languages } from 'lucide-vue-next'
import { LANGS } from '~/composables/useLang'

const { lang, setLang, t } = useLang()
</script>

<template>
  <div class="inline-flex items-center gap-2 text-sm" role="group" :aria-label="t('lang.label')">
    <Languages class="h-4 w-4 text-slate-500" aria-hidden="true" />
    <div class="inline-flex rounded-full border border-slate-200 bg-white p-0.5">
      <button
        v-for="code in LANGS"
        :key="code"
        type="button"
        :lang="code"
        :aria-pressed="lang === code"
        :title="t(code === 'vi' ? 'lang.vi' : 'lang.en')"
        :class="[
          'rounded-full px-2.5 py-0.5 font-semibold uppercase transition',
          lang === code ? 'bg-brand-700 text-white' : 'text-slate-700 hover:bg-slate-100',
        ]"
        @click="setLang(code)"
      >
        {{ code }}
      </button>
    </div>
  </div>
</template>
