<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import { ChevronRight, Lock, Plus, Search, Unlock, X } from 'lucide-vue-next'
import type { IssuedPassword, Tenant } from '~/types'

const { tenants, loading, loadError, load, addTenant, toggleLock } = useTenants()
const { t } = useLang()

// Gói nghiệp vụ đã cài và gói bật cho từng đơn vị.
const { load: loadModules, modulesOf, has, kinds, kindTitle, modulesForKind } = useModules()

// Số thủ tục đang mở của từng xã lấy từ danh mục thủ tục (chỉ khi cài gói xã).
const { procedures, load: loadProcedures, openCount } = useProcedures()

// Mở trang là lấy danh sách đơn vị và gói từ API; danh mục thủ tục chỉ có khi cài gói xã.
onMounted(async () => {
  await Promise.all([load(), loadModules()])
  if (xaInstalled.value) await loadProcedures()
})

// Tìm theo mã hoặc tên, lọc theo trạng thái: dùng được khi có hàng trăm xã.
const query = ref('')
const statusFilter = ref<'all' | 'active' | 'locked'>('all')
const visible = computed(() => {
  const q = query.value.trim().toLowerCase()
  return tenants.value.filter(
    (t) =>
      (statusFilter.value === 'all' || t.status === statusFilter.value) &&
      (!q || t.code.includes(q) || t.name.toLowerCase().includes(q)),
  )
})

// Thêm đơn vị kèm gói nghiệp vụ và tài khoản lãnh đạo: một lần gọi lõi, mật khẩu tạm chỉ hiện một lần.
// Chọn loại đơn vị trước (mặc định loại đầu tiên); chỉ hiện, chỉ chọn được gói dùng cho loại đó, gói định nghĩa loại
// được chọn sẵn.
const showForm = ref(false)
const defaultModules = (kind: string) =>
  modulesForKind(kind)
    .filter((m) => m.kind_code === kind)
    .map((m) => m.name)
const emptyForm = () => {
  const kind = kinds.value[0]?.code ?? ''
  return {
    code: '',
    name: '',
    leaderUsername: '',
    leaderFullName: '',
    leaderEmail: '',
    kind,
    modules: defaultModules(kind),
  }
}
const form = reactive(emptyForm())
const formModules = computed(() => modulesForKind(form.kind))
watch(
  () => form.kind,
  (kind) => {
    form.modules = defaultModules(kind)
  },
)
const error = ref<string | null>(null)
const saving = ref(false)
const issued = ref<IssuedPassword | null>(null)

function openForm() {
  Object.assign(form, emptyForm())
  error.value = null
  issued.value = null
  showForm.value = true
}

async function submit() {
  saving.value = true
  const r = await addTenant(form)
  saving.value = false
  error.value = r.error
  if (!r.error) {
    showForm.value = false
    issued.value = r.leader ?? null
  }
}

async function confirmToggle(tenant: Tenant) {
  const question = t(tenant.status === 'active' ? 'tenants.confirmLock' : 'tenants.confirmUnlock', {
    name: tenant.name,
  })
  if (window.confirm(question)) {
    const message = await toggleLock(tenant)
    if (message) window.alert(message)
  }
}
</script>

<template>
  <section>
    <div class="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 class="text-2xl font-bold">{{ t('tenants.title') }}</h1>
        <p class="mt-1 text-slate-600">
          {{ t('tenants.lead') }}
        </p>
      </div>
      <button
        type="button"
        class="inline-flex h-11 items-center gap-2 rounded-md bg-brand-700 px-4 font-semibold text-white hover:bg-brand-800"
        @click="openForm"
      >
        <Plus class="h-4 w-4" aria-hidden="true" />
        {{ t('tenants.add') }}
      </button>
    </div>

    <form
      v-if="showForm"
      class="mt-6 rounded-lg border border-slate-200 bg-white p-5"
      novalidate
      @submit.prevent="submit"
    >
      <div class="flex items-center justify-between">
        <h2 class="text-lg font-semibold">{{ t('tenants.addNew') }}</h2>
        <button
          type="button"
          class="rounded p-1 text-slate-500 hover:bg-slate-100"
          :aria-label="t('common.close')"
          @click="showForm = false"
        >
          <X class="h-5 w-5" aria-hidden="true" />
        </button>
      </div>

      <div class="mt-4 grid gap-4 md:grid-cols-2">
        <div>
          <label for="tenant-code" class="block text-sm font-medium">{{ t('tenants.code') }}</label>
          <input
            id="tenant-code"
            v-model.trim="form.code"
            type="text"
            autocomplete="off"
            class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
            aria-describedby="tenant-code-hint"
          />
          <p id="tenant-code-hint" class="mt-1 text-sm text-slate-500">
            {{ t('tenants.codeHint') }}
          </p>
        </div>
        <div>
          <label for="tenant-name" class="block text-sm font-medium">{{ t('tenants.name') }}</label>
          <input
            id="tenant-name"
            v-model="form.name"
            type="text"
            autocomplete="off"
            class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
          />
        </div>
      </div>

      <fieldset class="mt-5 border-t border-slate-200 pt-4">
        <legend class="pr-2 text-base font-semibold">{{ t('tenants.kindAndModules') }}</legend>
        <div v-if="kinds.length" class="mt-2 max-w-sm">
          <label for="tenant-kind" class="block text-sm font-medium">{{ t('tenants.kind') }}</label>
          <select
            id="tenant-kind"
            v-model="form.kind"
            class="mt-1 h-11 w-full rounded-md border border-slate-300 bg-white px-3"
          >
            <option v-for="k in kinds" :key="k.code" :value="k.code">{{ k.title }}</option>
          </select>
        </div>
        <p class="mt-3 text-sm text-slate-500">
          {{ t('tenants.kindHint') }}
        </p>
        <div class="mt-3 flex flex-wrap gap-x-6 gap-y-2">
          <label v-for="m in formModules" :key="m.name" class="flex items-center gap-2 text-sm">
            <input v-model="form.modules" type="checkbox" :value="m.name" class="h-4 w-4" />
            <b>{{ m.title }}</b>
          </label>
          <span v-if="formModules.length === 0" class="text-sm text-slate-500">{{
            t('tenants.noModulesForKind')
          }}</span>
        </div>
      </fieldset>

      <fieldset class="mt-5 border-t border-slate-200 pt-4">
        <legend class="pr-2 text-base font-semibold">{{ t('tenants.leaderAccount') }}</legend>
        <p class="text-sm text-slate-500">
          {{ t('tenants.leaderHint') }}
        </p>
        <div class="mt-3 grid gap-4 md:grid-cols-3">
          <div>
            <label for="leader-username" class="block text-sm font-medium">{{ t('tenants.username') }}</label>
            <input
              id="leader-username"
              v-model.trim="form.leaderUsername"
              type="text"
              autocomplete="off"
              autocapitalize="none"
              spellcheck="false"
              class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
              aria-describedby="leader-username-hint"
            />
            <p id="leader-username-hint" class="mt-1 text-sm text-slate-500">{{ t('tenants.usernameHint') }}</p>
          </div>
          <div>
            <label for="leader-name" class="block text-sm font-medium">{{ t('tenants.fullName') }}</label>
            <input
              id="leader-name"
              v-model="form.leaderFullName"
              type="text"
              autocomplete="off"
              class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
            />
          </div>
          <div>
            <label for="leader-email" class="block text-sm font-medium">
              Email <span class="font-normal text-slate-500">{{ t('tenants.optional') }}</span>
            </label>
            <input
              id="leader-email"
              v-model.trim="form.leaderEmail"
              type="email"
              autocomplete="off"
              class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
            />
          </div>
        </div>
      </fieldset>

      <p v-if="error" role="alert" class="mt-4 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
        {{ error }}
      </p>

      <div class="mt-5 flex gap-3">
        <button
          type="submit"
          :disabled="saving"
          class="h-11 rounded-md bg-brand-700 px-5 font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
        >
          {{ saving ? t('tenants.creating') : t('tenants.create') }}
        </button>
        <button
          type="button"
          class="h-11 rounded-md border border-slate-300 px-5 font-semibold hover:bg-slate-100"
          @click="showForm = false"
        >
          {{ t('common.cancel') }}
        </button>
      </div>
    </form>

    <IssuedPasswordNotice v-if="issued" class="mt-6" :issued="issued" @close="issued = null" />

    <div class="mt-6 flex flex-wrap items-center gap-3">
      <label class="relative block w-full max-w-sm">
        <span class="sr-only">{{ t('tenants.search') }}</span>
        <Search class="pointer-events-none absolute left-3 top-3 h-5 w-5 text-slate-400" aria-hidden="true" />
        <input
          v-model="query"
          type="search"
          :placeholder="t('tenants.searchPlaceholder')"
          class="h-11 w-full rounded-md border border-slate-300 pl-10 pr-3"
        />
      </label>
      <label class="flex items-center gap-2 text-sm">
        {{ t('tenants.status') }}
        <select v-model="statusFilter" class="h-11 rounded-md border border-slate-300 px-3">
          <option value="all">{{ t('tenants.all') }}</option>
          <option value="active">{{ t('common.active') }}</option>
          <option value="locked">{{ t('common.locked') }}</option>
        </select>
      </label>
      <span class="text-sm text-slate-500">{{
        t('tenants.count', { shown: visible.length, total: tenants.length })
      }}</span>
    </div>

    <p v-if="loadError" role="alert" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
      {{ loadError }}
    </p>
    <div class="mt-6 overflow-x-auto rounded-lg border border-slate-200 bg-white">
      <!-- Bề rộng tối thiểu: màn hình hẹp thì cuộn ngang trong khung, không bóp cột làm chữ xuống từng dòng. -->
      <table class="w-full min-w-[1100px] text-left text-sm">
        <thead class="bg-slate-100 text-slate-700">
          <tr>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colCode') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colName') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colKind') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colModules') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colDossiers') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colOpen') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colStatus') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 font-semibold">{{ t('tenants.colCreated') }}</th>
            <th scope="col" class="whitespace-nowrap px-4 py-3 text-right font-semibold">
              {{ t('tenants.colActions') }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="tenant in visible" :key="tenant.id" class="border-t border-slate-200">
            <td class="px-4 py-3 font-mono whitespace-nowrap">{{ tenant.code }}</td>
            <td class="min-w-[13rem] px-4 py-3">
              <NuxtLink :to="`/xa/${tenant.code}`" class="font-semibold text-brand-700 hover:underline">
                {{ tenant.name }}
              </NuxtLink>
            </td>
            <td class="whitespace-nowrap px-4 py-3">{{ kindTitle(tenant.kind) }}</td>
            <td class="px-4 py-3">
              <span
                v-for="m in modulesOf(tenant.code)"
                :key="m.module"
                class="mr-1 inline-block whitespace-nowrap rounded-full bg-brand-50 px-2 py-0.5 text-xs font-semibold text-brand-800"
                :title="m.title"
                >{{ m.module }}</span
              >
              <span v-if="modulesOf(tenant.code).length === 0" class="text-slate-400">{{
                t('tenants.notEnabled')
              }}</span>
            </td>
            <td class="whitespace-nowrap px-4 py-3">
              {{ has(tenant.code, 'xa') ? (tenant.dossier_count ?? 0) : '—' }}
            </td>
            <td class="whitespace-nowrap px-4 py-3">
              <template v-if="has(tenant.code, 'xa')">{{ openCount(tenant.code) }} / {{ procedures.length }}</template>
              <template v-else>—</template>
            </td>
            <td class="px-4 py-3">
              <span
                class="inline-flex items-center gap-1 whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-semibold"
                :class="tenant.status === 'active' ? 'bg-green-100 text-green-800' : 'bg-slate-200 text-slate-700'"
              >
                <Lock v-if="tenant.status === 'locked'" class="h-3 w-3" aria-hidden="true" />
                {{ tenant.status === 'active' ? t('common.active') : t('common.locked') }}
              </span>
            </td>
            <td class="px-4 py-3 whitespace-nowrap">
              {{ formatDateTime(tenant.created_at) }}
            </td>
            <td class="px-4 py-3 text-right whitespace-nowrap">
              <NuxtLink
                :to="`/xa/${tenant.code}`"
                class="mr-2 inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
              >
                {{ t('tenants.details') }} <ChevronRight class="h-4 w-4" aria-hidden="true" />
              </NuxtLink>
              <button
                type="button"
                class="inline-flex h-9 items-center gap-2 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                @click="confirmToggle(tenant)"
              >
                <component :is="tenant.status === 'active' ? Lock : Unlock" class="h-4 w-4" aria-hidden="true" />
                {{ tenant.status === 'active' ? t('tenants.lock') : t('tenants.unlock') }}
              </button>
            </td>
          </tr>
          <tr v-if="loading && tenants.length === 0">
            <td colspan="9" class="px-4 py-8 text-center text-slate-500">{{ t('tenants.loading') }}</td>
          </tr>
          <tr v-else-if="tenants.length > 0 && visible.length === 0">
            <td colspan="9" class="px-4 py-8 text-center text-slate-500">{{ t('tenants.noMatch') }}</td>
          </tr>
          <tr v-else-if="tenants.length === 0">
            <td colspan="9" class="px-4 py-8 text-center text-slate-500">
              {{ t('tenants.empty') }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <p class="mt-4 text-sm text-slate-500">
      {{ t('tenants.footer') }}
    </p>
  </section>
</template>
