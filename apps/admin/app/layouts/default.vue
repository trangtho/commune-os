<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import {
  Activity,
  BarChart3,
  Bot,
  Building2,
  LayoutDashboard,
  LogOut,
  Package,
  ScrollText,
  ShieldCheck,
} from 'lucide-vue-next'

const { username, logout } = useAuth()
const { t, lang } = useLang()
// Bản dịch chữ của các gói (dịch vụ bản địa hóa của lõi): tải khi vào và khi đổi ngôn ngữ.
const { load: loadCoreI18n } = useCoreI18n()
onMounted(loadCoreI18n)
watch(lang, loadCoreI18n)
const route = useRoute()
const config = useRuntimeConfig()
// Thanh bên cố định, không dài thêm theo số gói: danh mục riêng của từng gói (mục "catalogs" của module.json) vào từ
// trang "Gói nghiệp vụ".
const menu = [
  { to: '/', label: 'nav.overview', icon: LayoutDashboard },
  { to: '/xa', label: 'nav.tenants', icon: Building2 },
  // Trang danh mục dựng sẵn và trang riêng của gói (thủ tục của gói xã) thuộc mục này.
  { to: '/goi-nghiep-vu', label: 'nav.modules', icon: Package, also: ['/danh-muc', '/thu-tuc', '/goi-thu-tuc'] },
  { to: '/so-cai', label: 'nav.ledger', icon: ScrollText },
  { to: '/tac-tu', label: 'nav.agents', icon: Bot },
  { to: '/tinh-trang', label: 'nav.status', icon: Activity },
  { to: '/giam-sat', label: 'nav.monitoring', icon: BarChart3 },
  { to: '/kiem-dinh-he-thong', label: 'nav.quality', icon: ShieldCheck },
] as const
const under = (to: string) => route.path === to || route.path.startsWith(`${to}/`)
const isActive = (item: (typeof menu)[number]) =>
  item.to === '/' ? route.path === '/' : under(item.to) || (item.also ?? []).some(under)
</script>

<template>
  <div class="admin-app-shell min-h-screen md:flex md:gap-5 md:p-4">
    <aside
      class="border-b border-slate-200 bg-white md:sticky md:top-4 md:flex md:h-[calc(100vh-2rem)] md:w-60 md:shrink-0 md:flex-col md:rounded-2xl md:border"
    >
      <div class="flex items-center gap-3 px-5 py-4">
        <img src="/images/logo-communeos.svg" alt="" width="40" height="40" class="h-10 w-10 shrink-0" />
        <div>
          <p class="text-lg font-bold text-brand-800">CommuneOS</p>
          <p class="text-sm text-slate-600">{{ t('app.subtitle') }}</p>
        </div>
      </div>
      <nav class="flex gap-1 overflow-x-auto px-3 pb-3 md:block md:flex-1 md:space-y-1" :aria-label="t('nav.label')">
        <NuxtLink
          v-for="item in menu"
          :key="item.to"
          :to="item.to"
          :aria-current="isActive(item) ? 'page' : undefined"
          :class="[
            'flex items-center gap-3 whitespace-nowrap rounded-lg px-3 py-2.5 text-sm font-semibold transition md:whitespace-normal',
            isActive(item) ? 'bg-brand-100 text-brand-800' : 'text-slate-700 hover:bg-brand-50',
          ]"
        >
          <component :is="item.icon" class="h-[18px] w-[18px] shrink-0" aria-hidden="true" />
          {{ t(item.label) }}
        </NuxtLink>
      </nav>
      <div class="hidden border-t border-slate-200 px-5 py-3 text-sm md:block">
        <LangSwitch class="mb-3" />
        <p class="truncate text-slate-600">
          {{ t('session.signedInAs') }} <b class="font-semibold text-slate-800">{{ username }}</b>
        </p>
        <button
          type="button"
          class="mt-2 inline-flex items-center gap-2 font-semibold text-slate-700 hover:text-brand-700"
          @click="logout"
        >
          <LogOut class="h-4 w-4" aria-hidden="true" />
          {{ t('session.logout') }}
        </button>
      </div>
    </aside>

    <main class="admin-content min-w-0 flex-1 p-3 md:p-0">
      <div class="admin-sheet"><slot /></div>
      <footer class="admin-footer" :aria-label="t('footer.label')">
        {{ t('footer.line', { version: config.public.appVersion }) }} ·
        <a :href="String(config.public.sourceUrl)" target="_blank" rel="noopener noreferrer">{{
          t('footer.source')
        }}</a>
        · {{ t('footer.team') }}
      </footer>
      <div class="mt-3 flex flex-wrap items-center gap-3 md:hidden">
        <button
          type="button"
          class="inline-flex items-center gap-2 rounded-lg bg-white px-3 py-2 text-sm font-semibold text-slate-700"
          @click="logout"
        >
          <LogOut class="h-4 w-4" aria-hidden="true" />
          {{ t('session.logoutAs', { name: username }) }}
        </button>
        <LangSwitch />
      </div>
    </main>
  </div>
</template>
