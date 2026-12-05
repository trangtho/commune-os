<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
const offline = ref(false)
function update() {
  offline.value = !navigator.onLine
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
</template>
