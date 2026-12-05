<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
type Row = {
  code: string
  title: string
  category: string
  version: string
  sla_days: number
  documents: { code: string; name: string; required: boolean }[]
}
const { data, pending, error, refresh } = await useFetch<{
  items: Row[]
  generated_at: string
  source: string
  schema_version: string
  license: string | null
}>('/api/open-data/catalog')
const search = ref('')
const page = ref(1)
const filtered = computed(() =>
  (data.value?.items || []).filter((r) =>
    `${r.code} ${r.title} ${r.category}`.toLowerCase().includes(search.value.trim().toLowerCase()),
  ),
)
const visible = computed(() => filtered.value.slice((page.value - 1) * 20, page.value * 20))
watch(search, () => (page.value = 1))
</script>
<template>
  <div class="space-y-4">
    <section class="panel space-y-3 p-4 sm:p-6">
      <h2 class="text-xl font-black">Danh mục dữ liệu công khai</h2>
      <NuxtLink to="/dia-gioi-hanh-chinh" class="btn-outline">Tra cứu địa giới hành chính và mã bưu chính</NuxtLink>
      <p class="text-sm text-muted">
        Chỉ chứa thủ tục đã công bố và yêu cầu giấy tờ; không chứa thông tin công dân, hồ sơ hoặc tài khoản. Dữ liệu
        minh họa cần đối chiếu quy định hiện hành. Giấy phép tái sử dụng dữ liệu cần được cơ quan có thẩm quyền xác
        nhận.
      </p>
      <p v-if="data" class="text-xs text-muted">
        Nguồn: {{ data.source }} · Schema {{ data.schema_version }} · Xuất lúc {{ data.generated_at }}
      </p>
      <div class="flex flex-wrap gap-2">
        <a class="btn-outline" href="/api/open-data/catalog" download="communeos-catalog.json">Tải JSON</a>
        <a class="btn-outline" href="/api/open-data/catalog?format=csv">Tải CSV</a>
        <a class="btn-outline" href="/api/open-data/schema" download="catalog.schema.json">JSON Schema</a>
      </div>
      <label class="block text-sm font-semibold"
        >Tìm thủ tục<input v-model="search" class="field mt-1" type="search"
      /></label>
    </section>
    <p v-if="pending" role="status">Đang tải danh mục…</p>
    <section v-else-if="error" class="panel p-4" role="alert">
      Không tải được dữ liệu. <button class="btn-outline" @click="refresh()">Thử lại</button>
    </section>
    <section v-else class="panel space-y-3 p-4">
      <p class="text-sm text-muted">{{ filtered.length }} thủ tục</p>
      <article v-for="r in visible" :key="r.code" class="border-b pb-3 last:border-0">
        <NuxtLink :to="`/thu-tuc/${r.code}`" class="font-bold text-brand-700">{{ r.title }}</NuxtLink>
        <p class="text-xs text-muted">{{ r.category }} · {{ r.code }} · v{{ r.version }} · {{ r.sla_days }} ngày</p>
        <details class="mt-2 text-sm">
          <summary>{{ r.documents.length }} yêu cầu giấy tờ</summary>
          <ul class="list-disc pl-5">
            <li v-for="doc in r.documents" :key="doc.code">
              {{ doc.name }} ({{ doc.required ? 'Bắt buộc' : 'Tùy chọn' }})
            </li>
          </ul>
        </details>
      </article>
      <div class="flex flex-wrap items-center gap-2">
        <button class="btn-outline" :disabled="page <= 1" @click="page--">Trang trước</button
        ><span>Trang {{ page }}</span
        ><button class="btn-outline" :disabled="page * 20 >= filtered.length" @click="page++">Trang sau</button>
      </div>
    </section>
  </div>
</template>
