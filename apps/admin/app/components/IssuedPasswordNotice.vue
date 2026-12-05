<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { Check, Copy, KeyRound, X } from 'lucide-vue-next'
import type { IssuedPassword } from '~/types'

// Mật khẩu tạm chỉ hiện một lần: hệ thống không lưu lại, đóng là mất. Lãnh đạo phải đổi khi đăng nhập lần đầu.
const props = defineProps<{ issued: IssuedPassword; title?: string }>()
defineEmits<{ close: [] }>()

const { t } = useLang()
const copied = ref(false)
const copyFailed = ref(false)
async function copy() {
  copyFailed.value = false
  try {
    await navigator.clipboard.writeText(`${props.issued.username}\n${props.issued.temporaryPassword}`)
    copied.value = true
    setTimeout(() => (copied.value = false), 2000)
  } catch {
    copyFailed.value = true
    copied.value = false
  }
}
</script>

<template>
  <div role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-5">
    <div class="flex items-start justify-between gap-3">
      <h2 class="flex items-center gap-2 text-lg font-semibold text-amber-900">
        <KeyRound class="h-5 w-5" aria-hidden="true" />
        {{ title ?? t('issued.title') }}
      </h2>
      <button
        type="button"
        class="rounded p-1 text-amber-800 hover:bg-amber-100"
        :aria-label="t('common.close')"
        @click="$emit('close')"
      >
        <X class="h-5 w-5" aria-hidden="true" />
      </button>
    </div>
    <dl class="mt-3 grid gap-2 text-sm sm:grid-cols-[10rem_1fr]">
      <dt class="text-amber-900">{{ t('issued.username') }}</dt>
      <dd class="font-mono font-semibold">{{ issued.username }}</dd>
      <dt class="text-amber-900">{{ t('issued.password') }}</dt>
      <dd class="font-mono text-lg font-bold tracking-wider">{{ issued.temporaryPassword }}</dd>
    </dl>
    <p class="mt-3 text-sm text-amber-900">
      {{ t('issued.noteBefore') }} <b>{{ t('issued.once') }}</b
      >{{ t('issued.noteAfter') }}
    </p>
    <button
      type="button"
      class="mt-3 inline-flex h-10 items-center gap-2 rounded-md border border-amber-400 bg-white px-4 text-sm font-semibold hover:bg-amber-100"
      @click="copy"
    >
      <component :is="copied ? Check : Copy" class="h-4 w-4" aria-hidden="true" />
      {{ copied ? t('issued.copied') : t('issued.copy') }}
    </button>
    <p v-if="copyFailed" role="status" class="mt-2 text-sm text-amber-900">
      {{ t('issued.copyFailed') }}
    </p>
  </div>
</template>
