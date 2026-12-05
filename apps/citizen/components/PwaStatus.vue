<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
const offline = ref(false)
const installed = ref(false)
const ready = useState('pwa-available', () => false)
function update() {
  offline.value = !navigator.onLine
  installed.value = matchMedia('(display-mode: standalone)').matches
}
onMounted(() => {
  update()
  window.addEventListener('online', update)
  window.addEventListener('offline', update)
})
onBeforeUnmount(() => {
  window.removeEventListener('online', update)
  window.removeEventListener('offline', update)
})
</script>
<template>
  <div v-if="offline" class="border-b bg-amber-50 px-3 py-2 text-xs text-amber-900" role="status">
    Mất kết nối. Không gửi lại hồ sơ trước khi kiểm tra trạng thái. Chỉ bản nháp đã lưu trên máy chủ mới được phục hồi.
  </div>
  <details v-else-if="ready && !installed" class="border-b bg-slate-50 px-3 py-1 text-xs">
    <summary class="cursor-pointer">Cài CommuneOS trên thiết bị</summary>
    <p class="py-1">
      Mở menu trình duyệt → Cài đặt ứng dụng hoặc Thêm vào màn hình chính. Trên iOS dùng menu Chia sẻ của Safari. Nếu
      chưa có tùy chọn, tiếp tục sử dụng website bình thường.
    </p>
  </details>
</template>
