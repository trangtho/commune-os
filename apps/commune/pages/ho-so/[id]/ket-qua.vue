<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { ArrowLeft, CheckCircle2, Info, Printer } from 'lucide-vue-next'
import type { Application } from '~/types/models'
const id = String(useRoute().params.id)
const { data: c, error } = await useFetch<Application>(`/api/applications/${id}`, { key: `staff-application:${id}` })
const { date } = useFormat()
const { data: actor } = await useFetch<{ authenticated: boolean; role?: string }>('/api/auth/me')
const issuing = ref(false)
const issueMessage = ref('')
const config = useRuntimeConfig()
async function issueResult() {
  if (issuing.value || !window.confirm('Phát hành phiếu kết quả PAdES mô phỏng? Không có giá trị pháp lý.')) return
  issuing.value = true
  issueMessage.value = ''
  try {
    await $fetch(`/api/applications/${encodeURIComponent(id)}/issue-result`, {
      method: 'POST',
      body: { confirmed: true },
    })
    issueMessage.value = 'Đã phát hành phiếu ký thử nghiệm. Công dân có thể tải từ trang kết quả.'
  } catch (e: any) {
    issueMessage.value = e?.data?.statusMessage || 'Chưa thể phát hành; kiểm tra cấu hình dịch vụ.'
  } finally {
    issuing.value = false
  }
}
function printDemo() {
  if (import.meta.client) window.print()
}
</script>
<template>
  <div class="space-y-4">
    <NuxtLink :to="`/ho-so/${id}`" class="inline-flex items-center gap-1 text-sm font-bold text-brand-700 print:hidden"
      ><ArrowLeft :size="16" /> Chi tiết hồ sơ</NuxtLink
    >
    <div v-if="error" class="panel p-6 text-rose-600">Không tìm thấy hồ sơ hoặc không có quyền truy cập.</div>
    <div v-else-if="c" class="panel space-y-5 p-6">
      <div class="flex items-center justify-between">
        <div>
          <h2 class="text-2xl font-black">Kết quả giải quyết</h2>
          <p class="text-sm text-muted">{{ c.procedure_title }}</p>
        </div>
        <CheckCircle2 v-if="c.status === 'completed'" :size="40" class="text-green-600" />
      </div>
      <div v-if="c.status !== 'completed'" class="rounded-lg bg-amber-50 p-4 text-sm text-amber-800">
        Hồ sơ chưa có kết quả. Vui lòng cập nhật trạng thái thành Hoàn thành.
      </div>
      <template v-else
        ><div class="rounded-lg border border-green-200 bg-green-50 p-4 text-green-800">
          <b>Trạng thái: Đã hoàn thành</b>
          <p class="mt-1 text-sm">{{ c.result_note || 'Hồ sơ đã được xử lý (mô phỏng).' }}</p>
        </div>
        <div class="grid gap-3 text-sm sm:grid-cols-2">
          <div>
            <small class="block text-muted">Mã hồ sơ</small><b>{{ id }}</b>
          </div>
          <div>
            <small class="block text-muted">Người nộp</small><b>{{ c.applicant_name }}</b>
          </div>
          <div>
            <small class="block text-muted">Thủ tục</small><b>{{ c.procedure_title }}</b>
          </div>
          <div>
            <small class="block text-muted">Ngày xử lý</small><b>{{ date(c.updated_at) }}</b>
          </div>
        </div>
        <div class="rounded-xl border-2 border-dashed border-brand-200 bg-brand-50 p-5 text-center">
          <Info class="mx-auto mb-2 text-brand-600" :size="28" /><b>PHIẾU KẾT QUẢ MẪU</b>
          <p class="mt-2 text-sm text-muted">
            Không có chữ ký số, con dấu hoặc văn bản hành chính thật. Không được dùng làm giấy tờ pháp lý.
          </p>
        </div>
        <div
          v-if="
            actor?.role === 'admin' && config.public.demoMode && String(config.public.resultIssueEnabled) === 'true'
          "
          class="space-y-2 print:hidden"
        >
          <button class="btn-outline" :disabled="issuing" @click="issueResult">
            {{ issuing ? 'Đang phát hành…' : 'Phát hành phiếu PDF ký thử nghiệm' }}
          </button>
          <p v-if="issueMessage" role="status" class="text-sm">{{ issueMessage }}</p>
        </div>
        <button class="btn-outline print:hidden" @click="printDemo">
          <Printer :size="16" /> In thông tin mô phỏng
        </button></template
      >
    </div>
  </div>
</template>
