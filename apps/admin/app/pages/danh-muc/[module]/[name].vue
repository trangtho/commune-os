<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { ArrowLeft, Pencil, Plus, X } from 'lucide-vue-next'
import type { Catalog, CatalogField } from '~/composables/useCatalogs'

// Trang danh mục dựng sẵn cho mọi gói (mục "catalogs" của module.json; core/db/init/16-danh-muc.sql): bảng các mục,
// form thêm/sửa sinh từ "fields". Đọc bảng ảo api.<view>, lưu bằng api.<save>(p_data jsonb) của gói; bật cho từng đơn
// vị ở trang chi tiết đơn vị. Lõi và bảng quản trị không biết danh mục cụ thể nào.
type Row = Record<string, unknown> & { enabled_tenants?: string[] }

const route = useRoute()
const { api } = useApi()
const { t } = useLang()
const { catalogs, load: loadCatalogs } = useCatalogs()
const catalog = computed<Catalog | undefined>(() =>
  catalogs.value.find((c) => c.module === route.params.module && c.name === route.params.name),
)
const rows = ref<Row[]>([])
const error = ref<string | null>(null)
const loading = ref(false)
const editing = ref<Row | null>(null)
const isNew = ref(false)
const saving = ref(false)

async function loadRows() {
  if (!catalog.value?.view) return
  loading.value = true
  error.value = null
  try {
    rows.value = await api<Row[]>(`/${catalog.value.view}`)
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    loading.value = false
  }
}

function startNew() {
  isNew.value = true
  editing.value = Object.fromEntries(
    (catalog.value?.fields ?? []).map((f) => [f.name, f.type === 'boolean' ? true : f.type === 'number' ? null : '']),
  )
}
function startEdit(r: Row) {
  isNew.value = false
  editing.value = { ...r }
}

const show = (f: CatalogField, v: unknown) =>
  f.type === 'boolean'
    ? v
      ? t('common.yes')
      : t('common.no')
    : v === null || v === undefined || v === ''
      ? '—'
      : String(v)

async function save() {
  if (!catalog.value?.save || !editing.value) return
  const missing = catalog.value.fields.find(
    (f) =>
      f.required &&
      (editing.value![f.name] === '' || editing.value![f.name] === null || editing.value![f.name] === undefined),
  )
  if (missing) {
    error.value = t('catalog.required', { field: missing.label.toLowerCase() })
    return
  }
  saving.value = true
  error.value = null
  try {
    const data = Object.fromEntries(
      catalog.value.fields.map((f) => {
        const v = editing.value![f.name]
        return [f.name, f.type === 'number' ? (v === '' || v === null ? null : Number(v)) : v]
      }),
    )
    await api(`/rpc/${catalog.value.save}`, { method: 'POST', body: { p_data: data } })
    editing.value = null
    await loadRows()
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    saving.value = false
  }
}

watch(catalog, loadRows)
onMounted(async () => {
  if (!catalogs.value.length) await loadCatalogs()
  await loadRows()
})
</script>

<template>
  <section>
    <NuxtLink
      to="/goi-nghiep-vu"
      class="inline-flex items-center gap-1 text-sm font-semibold text-brand-700 hover:underline"
    >
      <ArrowLeft class="h-4 w-4" aria-hidden="true" /> {{ t('procs.back') }}
    </NuxtLink>
    <p v-if="catalogs.length && !catalog" class="rounded-md bg-red-50 px-3 py-2 text-red-700">
      {{ t('catalog.notFound') }}
    </p>

    <template v-if="catalog">
      <div class="mt-3 flex flex-wrap items-start justify-between gap-4">
        <div>
          <p class="text-sm font-semibold text-slate-500">{{ catalog.module_title }}</p>
          <h1 class="mt-1 text-2xl font-bold">{{ catalog.title }}</h1>
          <p v-if="catalog.description" class="mt-2 max-w-2xl text-slate-600">{{ catalog.description }}</p>
        </div>
        <button
          v-if="catalog.save"
          type="button"
          class="inline-flex h-11 items-center gap-2 rounded-md bg-brand-700 px-4 font-semibold text-white hover:bg-brand-800"
          @click="startNew"
        >
          <Plus class="h-4 w-4" aria-hidden="true" />
          {{ t('catalog.add') }}
        </button>
      </div>

      <p v-if="error" role="alert" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
        {{ error }}
      </p>

      <form v-if="editing" class="mt-6 rounded-lg border border-slate-200 bg-white p-5" @submit.prevent="save">
        <div class="flex items-center justify-between">
          <h2 class="text-lg font-semibold">{{ isNew ? t('catalog.addTitle') : t('catalog.editTitle') }}</h2>
          <button
            type="button"
            class="rounded-md p-1 text-slate-600 hover:bg-slate-100"
            :aria-label="t('common.close')"
            @click="editing = null"
          >
            <X class="h-5 w-5" aria-hidden="true" />
          </button>
        </div>
        <div class="mt-4 grid gap-4 md:grid-cols-2">
          <div v-for="f in catalog.fields" :key="f.name" :class="f.type === 'textarea' ? 'md:col-span-2' : ''">
            <label v-if="f.type === 'boolean'" class="flex items-center gap-2 text-sm font-medium">
              <input v-model="editing[f.name]" type="checkbox" class="h-4 w-4" />
              {{ f.label }}
            </label>
            <template v-else>
              <label :for="`f-${f.name}`" class="block text-sm font-medium">
                {{ f.label }}<span v-if="f.required" class="text-red-600"> *</span>
              </label>
              <textarea
                v-if="f.type === 'textarea'"
                :id="`f-${f.name}`"
                v-model="editing[f.name]"
                rows="3"
                class="mt-1 w-full rounded-md border border-slate-300 px-3 py-2"
              />
              <input
                v-else
                :id="`f-${f.name}`"
                v-model="editing[f.name]"
                :type="f.type === 'number' ? 'number' : 'text'"
                :readonly="!isNew && f.name === catalog.key"
                class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3 read-only:bg-slate-100"
              />
            </template>
          </div>
        </div>
        <div class="mt-5 flex gap-3">
          <button
            type="submit"
            class="h-11 rounded-md bg-brand-700 px-5 font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
            :disabled="saving"
          >
            {{ saving ? t('catalog.saving') : t('common.save') }}
          </button>
          <button
            type="button"
            class="h-11 rounded-md border border-slate-300 px-5 font-semibold hover:bg-slate-100"
            @click="editing = null"
          >
            {{ t('common.cancel') }}
          </button>
        </div>
      </form>

      <div class="mt-6 overflow-x-auto rounded-lg border border-slate-200 bg-white">
        <table class="w-full min-w-[640px] text-left text-sm">
          <thead class="bg-slate-100 text-slate-700">
            <tr>
              <th
                v-for="f in catalog.fields"
                :key="f.name"
                scope="col"
                class="whitespace-nowrap px-4 py-3 font-semibold"
              >
                {{ f.label }}
              </th>
              <th v-if="catalog.tenant_toggle" scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">
                {{ t('catalog.tenants') }}
              </th>
              <th v-if="catalog.save" scope="col" class="px-4 py-3">
                <span class="sr-only">{{ t('catalog.actions') }}</span>
              </th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="r in rows" :key="String(r[catalog.key])" class="border-t border-slate-200">
              <td
                v-for="f in catalog.fields"
                :key="f.name"
                class="px-4 py-3"
                :class="f.name === catalog.key ? 'whitespace-nowrap' : ''"
              >
                {{ show(f, r[f.name]) }}
              </td>
              <td v-if="catalog.tenant_toggle" class="whitespace-nowrap px-4 py-3">
                {{ r.enabled_tenants?.length ?? 0 }}
              </td>
              <td v-if="catalog.save" class="whitespace-nowrap px-4 py-3 text-right">
                <button
                  type="button"
                  class="inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                  @click="startEdit(r)"
                >
                  <Pencil class="h-4 w-4" aria-hidden="true" />
                  {{ t('catalog.edit') }}
                </button>
              </td>
            </tr>
            <tr v-if="!loading && !rows.length">
              <td :colspan="catalog.fields.length + 2" class="px-4 py-8 text-center text-slate-500">
                {{ t('catalog.empty') }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-if="catalog.tenant_toggle" class="mt-3 text-sm text-slate-500">
        {{ t('catalog.toggleHint') }}
      </p>
    </template>
  </section>
</template>
