<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { ArrowRight, Package, Search } from 'lucide-vue-next'

// Các gói nghiệp vụ đã cài (COMMUNEOS_MODULES) và danh mục cấu hình riêng của từng gói (mục "catalogs" của module.json;
// core/db/init/16-danh-muc.sql). Một trang cho mọi gói, nên thanh bên không dài thêm khi cài thêm gói.
const { modules, tenantModules, load: loadModules, kindTitle } = useModules()
const { catalogs, linkOf, load: loadCatalogs } = useCatalogs()
const q = ref('')

const cards = computed(() => {
  const term = q.value.trim().toLowerCase()
  return modules.value
    .map((m) => ({
      ...m,
      tenants: tenantModules.value.filter((t) => t.module === m.name).length,
      kinds: m.tenant_kinds?.length ? m.tenant_kinds.map(kindTitle).join(', ') : 'Mọi loại đơn vị',
      catalogs: catalogs.value.filter((c) => c.module === m.name),
    }))
    .filter(
      (m) =>
        !term || m.title.toLowerCase().includes(term) || m.catalogs.some((c) => c.title.toLowerCase().includes(term)),
    )
})

onMounted(() => {
  loadModules()
  loadCatalogs()
})
</script>

<template>
  <section>
    <h1 class="text-2xl font-bold">Gói nghiệp vụ</h1>
    <p class="mt-2 max-w-2xl text-slate-600">
      Các gói đã cài trên lõi. Mỗi gói dùng cho một số loại đơn vị và có danh mục cấu hình riêng (thủ tục, loại đơn...).
      Bật, tắt gói cho từng đơn vị ở trang chi tiết đơn vị.
    </p>

    <div v-if="modules.length > 4" class="relative mt-6 max-w-md">
      <Search
        class="pointer-events-none absolute left-3 top-1/2 h-5 w-5 -translate-y-1/2 text-slate-400"
        aria-hidden="true"
      />
      <label for="module-search" class="sr-only">Tìm gói hoặc danh mục</label>
      <input
        id="module-search"
        v-model="q"
        type="search"
        placeholder="Tìm gói hoặc danh mục"
        class="h-11 w-full rounded-md border border-slate-300 pl-10 pr-3"
      />
    </div>

    <p v-if="!modules.length" class="mt-6 text-slate-600">Lõi chưa cài gói nghiệp vụ nào (biến COMMUNEOS_MODULES).</p>

    <div class="mt-6 grid gap-4 lg:grid-cols-2">
      <article v-for="m in cards" :key="m.name" class="flex flex-col rounded-lg border border-slate-200 bg-white p-5">
        <div class="flex items-start gap-3">
          <span class="grid h-10 w-10 shrink-0 place-items-center rounded-lg bg-brand-50 text-brand-700">
            <Package class="h-5 w-5" aria-hidden="true" />
          </span>
          <h2 class="min-w-0 text-lg font-semibold">{{ m.title }}</h2>
        </div>
        <dl class="mt-4 grid grid-cols-2 gap-x-4 gap-y-1 text-sm">
          <div>
            <dt class="text-slate-500">Dùng cho</dt>
            <dd>{{ m.kinds }}</dd>
          </div>
          <div>
            <dt class="text-slate-500">Đang dùng ở</dt>
            <dd>{{ m.tenants }} đơn vị</dd>
          </div>
        </dl>
        <div class="mt-4 flex flex-1 flex-wrap content-end gap-2">
          <NuxtLink
            v-for="c in m.catalogs"
            :key="c.name"
            :to="linkOf(c)"
            class="inline-flex h-10 items-center gap-2 rounded-md border border-brand-200 px-3 text-sm font-semibold text-brand-700 hover:bg-brand-50"
          >
            {{ c.title }}
            <ArrowRight class="h-4 w-4" aria-hidden="true" />
          </NuxtLink>
          <p v-if="!m.catalogs.length" class="text-sm text-slate-500">Gói không có danh mục cấu hình.</p>
        </div>
      </article>
    </div>
    <p v-if="modules.length && !cards.length" class="mt-6 text-slate-600">Không có gói nào khớp.</p>
  </section>
</template>
