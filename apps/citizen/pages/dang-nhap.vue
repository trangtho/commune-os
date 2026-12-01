<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { LogIn, LockKeyhole, ShieldCheck, House } from 'lucide-vue-next'
definePageMeta({ layout: 'blank' })
const { data: methods } = await useFetch<{
  password: boolean
  demo: boolean
  oidc: boolean
  vneid: boolean
  verifiedFacts: boolean
}>('/api/auth/methods')
const shareLocality = ref(false)
const sharePersonalData = ref(false)
const route = useRoute()
const username = ref(methods.value?.demo ? 'congdan.demo' : '')
const password = ref(methods.value?.demo ? 'Demo@2026!' : '')
const loading = ref(false)
const errorText = ref('')
async function login() {
  loading.value = true
  errorText.value = ''
  try {
    await $fetch('/api/auth/login', { method: 'POST', body: { username: username.value, password: password.value } })
    await refreshNuxtData('citizen-auth')
    const next = String(route.query.next || '/')
    await navigateTo(next.startsWith('/') && !next.startsWith('//') ? next : '/')
  } catch (e) {
    errorText.value = readableError(e)
  } finally {
    loading.value = false
  }
}
</script>
<template>
  <div class="grid min-h-screen lg:grid-cols-2">
    <div class="hero-gradient relative hidden items-center justify-center overflow-hidden p-12 text-white lg:flex">
      <div class="relative z-10 max-w-lg">
        <span class="mb-6 flex h-20 w-20 items-center justify-center rounded-2xl border border-white/40 bg-white/20"
          ><House :size="45"
        /></span>
        <h1 class="text-5xl font-black">CommuneOS</h1>
        <p class="mt-4 text-xl font-bold">Cổng dịch vụ hành chính công cấp xã</p>
        <p class="mt-5 text-sm leading-7 text-blue-50">
          Nộp hồ sơ trực tuyến · Theo dõi tiến độ · Minh bạch thông tin · Bảo vệ quyền truy cập của công dân.
        </p>
      </div>
    </div>
    <div class="flex items-center justify-center p-6">
      <form class="panel w-full max-w-md space-y-5 p-7" @submit.prevent="login">
        <div class="mb-6 text-center">
          <span class="mx-auto mb-3 grid h-14 w-14 place-items-center rounded-2xl bg-blue-100 text-brand-700"
            ><LockKeyhole :size="29"
          /></span>
          <h2 class="text-2xl font-black">Đăng nhập Công dân</h2>
          <p class="mt-1 text-sm text-muted">
            {{ methods?.demo ? 'Môi trường trình diễn với tài khoản mẫu' : 'Đăng nhập bằng tài khoản của bạn' }}
          </p>
        </div>
        <div v-if="methods?.demo" class="rounded-lg border border-blue-200 bg-blue-50 p-3 text-sm text-brand-800">
          <b>Thông tin đăng nhập demo</b>
          <p>Tên đăng nhập: <code>congdan.demo</code></p>
          <p>Mật khẩu: <code>Demo@2026!</code></p>
          <p class="mt-1 text-xs">Không sử dụng dữ liệu cá nhân thật.</p>
        </div>
        <div v-if="methods?.password">
          <label for="login-username" class="field-label">Tên đăng nhập</label
          ><input id="login-username" v-model="username" class="field" required autocomplete="username" />
        </div>
        <div v-if="methods?.password">
          <label for="login-password" class="field-label">Mật khẩu</label
          ><input
            id="login-password"
            v-model="password"
            class="field"
            type="password"
            required
            autocomplete="current-password"
          />
        </div>
        <p v-if="errorText" class="rounded-lg bg-rose-50 p-3 text-sm text-rose-700">{{ errorText }}</p>
        <button v-if="methods?.password" type="submit" class="btn-primary w-full" :disabled="loading">
          <LogIn :size="17" />{{ loading ? 'Đang xác thực...' : 'Đăng nhập' }}</button
        ><label v-if="methods?.vneid" class="flex items-start gap-2 rounded-lg border p-3 text-xs text-slate-700"
          ><input v-model="shareLocality" type="checkbox" class="mt-0.5 accent-blue-700" />Cho phép sử dụng mã địa
          phương cư trú được cấp qua kết nối định danh để gợi ý nơi tiếp nhận, nếu phía Identity cung cấp đúng dữ liệu
          đã thỏa thuận. Có thể chỉnh sửa sau trong Hồ sơ cá nhân.</label
        ><label
          v-if="methods?.verifiedFacts"
          class="flex items-start gap-2 rounded-lg border p-3 text-xs text-slate-700"
          ><input v-model="sharePersonalData" type="checkbox" class="mt-0.5 accent-blue-700" />Tôi đồng ý nhập những
          thuộc tính cá nhân được cho phép từ nguồn định danh đã phê duyệt để gợi ý tự điền biểu mẫu. Có thể kiểm tra
          nguồn từng trường trước khi áp dụng.</label
        ><a
          v-if="methods?.oidc"
          :href="`/api/auth/oidc/start?next=${encodeURIComponent(String(route.query.next || '/'))}&useResidence=${shareLocality ? '1' : '0'}&usePersonalData=${sharePersonalData ? '1' : '0'}`"
          class="btn-outline w-full justify-center"
          ><ShieldCheck :size="17" />
          {{ methods?.vneid ? 'Đăng nhập bằng VNeID' : 'Đăng nhập qua hệ thống định danh (OIDC)' }}</a
        >
        <p v-else class="rounded-lg bg-amber-50 p-3 text-xs text-amber-800">
          Đăng nhập VNeID chưa sẵn sàng. Cần kết nối được phê duyệt qua Identity của nhóm và liên kết tài khoản; không
          có đăng nhập VNeID giả lập.
        </p>
        <p class="text-center text-sm">
          Chưa có tài khoản? <NuxtLink to="/dang-ky" class="font-semibold text-brand-700">Đăng ký</NuxtLink>
        </p>
        <NuxtLink to="/" class="block text-center text-sm font-semibold text-brand-700">Quay về trang chủ</NuxtLink>
        <p class="flex items-start gap-1.5 text-xs leading-5 text-muted">
          <ShieldCheck :size="20" class="shrink-0" />OIDC sử dụng Authorization Code + PKCE và kiểm tra chữ ký ID token.
          Chỉ hiển thị tên VNeID khi nhà cung cấp định danh đã được cấu hình, phê duyệt và liên kết tài khoản công dân.
        </p>
      </form>
    </div>
  </div>
</template>
