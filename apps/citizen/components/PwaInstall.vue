<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { Smartphone } from 'lucide-vue-next'

type InstallPrompt = Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> }
const ready = useState('pwa-available', () => false)
const installEvent = useState<Event | null>('pwa-install-event', () => null)
const installed = ref(false)
const showHelp = ref(false)
onMounted(() => {
  installed.value = matchMedia('(display-mode: standalone)').matches
})
async function install() {
  const event = installEvent.value as InstallPrompt | null
  if (!event) {
    showHelp.value = !showHelp.value
    return
  }
  await event.prompt()
  const choice = await event.userChoice
  installEvent.value = null
  if (choice.outcome === 'accepted') installed.value = true
}
</script>
<template>
  <section v-if="ready && !installed" class="citizen-install" aria-labelledby="citizen-install-title">
    <Smartphone :size="20" class="shrink-0 text-brand-700" aria-hidden="true" />
    <div class="min-w-[12rem] flex-1">
      <p id="citizen-install-title" class="font-semibold text-ink">Dùng CommuneOS như một ứng dụng</p>
      <p>Mở nhanh từ màn hình chính điện thoại hoặc máy tính, không cần tải từ kho ứng dụng.</p>
      <p v-if="showHelp" class="mt-1" role="status">
        Mở menu trình duyệt, chọn “Cài đặt ứng dụng” hoặc “Thêm vào màn hình chính”. Trên iPhone, iPad: bấm nút Chia sẻ
        của Safari rồi chọn “Thêm vào MH chính”.
      </p>
    </div>
    <button
      type="button"
      class="btn-outline w-full shrink-0 sm:w-auto"
      :aria-expanded="installEvent ? undefined : showHelp"
      @click="install"
    >
      {{ installEvent ? 'Cài đặt' : showHelp ? 'Ẩn hướng dẫn' : 'Xem cách cài' }}
    </button>
  </section>
</template>
