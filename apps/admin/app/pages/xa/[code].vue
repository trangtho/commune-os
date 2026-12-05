<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->
<script setup lang="ts">
import {
  ArrowLeft,
  ExternalLink,
  FileText,
  KeyRound,
  Lock,
  Package,
  Plus,
  Search,
  ShieldCheck,
  Unlock,
  Users,
} from 'lucide-vue-next'
import type { IssuedPassword, LedgerCheck, Leader, Procedure } from '~/types'

// Một đơn vị: tổng quan, gói nghiệp vụ được bật, và (đơn vị dùng gói xã) các thủ tục được mở.
// Quản trị hệ thống cấu hình đơn vị nhưng KHÔNG xem nội dung hồ sơ của dân (chỉ số liệu tổng hợp).
const code = String(useRoute().params.code)
const { tenants, load: loadTenants, toggleLock } = useTenants()
const { t } = useLang()
const tr = t
const { modules, load: loadModules, has, setModule, xaInstalled, kindTitle, modulesForKind } = useModules()
const usesXa = computed(() => has(code, 'xa'))
const { procedures, load: loadProcedures, setForTenant, loadError } = useProcedures()
const { api } = useApi()
const config = useRuntimeConfig().public
const communeUrl = useCommuneUrl()

const tab = ref<string>('tong-quan')

// Danh mục của các gói đơn vị đang bật, bật/tắt theo đơn vị bằng trang dựng sẵn (mục "catalogs" của module.json). Gói có
// trang riêng tự lo phần này (thủ tục của gói xã: tab Thủ tục bên dưới).
const { catalogs, load: loadCatalogs } = useCatalogs()
const tenantCatalogs = computed(() =>
  catalogs.value.filter((c) => c.tenant_toggle && c.view && !c.page && has(code, c.module)),
)
const catalogTab = computed(() => tenantCatalogs.value.find((c) => tab.value === `dm:${c.module}/${c.name}`))
const catalogRows = ref<Record<string, unknown>[]>([])
async function loadCatalogRows() {
  if (!catalogTab.value?.view) return
  try {
    catalogRows.value = await api<Record<string, unknown>[]>(`/${catalogTab.value.view}`)
  } catch (e) {
    message.value = (e as Error).message
  }
}
watch(catalogTab, loadCatalogRows)
async function setCatalogItem(key: string, enabled: boolean) {
  const c = catalogTab.value
  if (!c?.tenant_toggle) return
  busy.value = true
  message.value = null
  try {
    await api(`/rpc/${c.tenant_toggle}`, { method: 'POST', body: { p_tenant: code, p_key: key, p_enabled: enabled } })
    await loadCatalogRows()
  } catch (e) {
    message.value = (e as Error).message
  } finally {
    busy.value = false
  }
}
const ledger = ref<LedgerCheck | null>(null)
const message = ref<string | null>(null)
const busy = ref(false)

const tenant = computed(() => tenants.value.find((t) => t.code === code))
// Chỉ gói dùng được cho loại của đơn vị; gói đang bật mà không hợp loại (cài trước khi có loại đơn vị) vẫn hiện để tắt.
const tenantModules = computed(() =>
  modules.value.filter((m) => modulesForKind(tenant.value?.kind).includes(m) || has(code, m.name)),
)
const isOpen = (p: Procedure) => p.enabled_tenants.includes(code)
const openTotal = computed(() => procedures.value.filter(isOpen).length)

async function loadAll() {
  await Promise.all([loadTenants(), loadModules(), loadCatalogs()])
  if (xaInstalled.value) await loadProcedures()
  try {
    const rows = await api<LedgerCheck[]>('/rpc/verify_ledger', {
      method: 'POST',
      body: { only_tenant: code },
    })
    ledger.value = rows[0] ?? null
  } catch {
    ledger.value = null
  }
}
onMounted(loadAll)

// ----- Tab Thủ tục: tìm, lọc theo lĩnh vực, bật/tắt từng thủ tục hoặc cả nhóm đang lọc -----
const query = ref('')
const category = ref('')
const show = ref<'all' | 'open' | 'closed'>('all')
const categories = computed(() => [...new Set(procedures.value.map((p) => p.category))].sort())
const visible = computed(() => {
  const q = query.value.trim().toLowerCase()
  return procedures.value.filter(
    (p) =>
      (!category.value || p.category === category.value) &&
      (show.value === 'all' || (show.value === 'open') === isOpen(p)) &&
      (!q || p.id.includes(q) || p.title.toLowerCase().includes(q)),
  )
})

async function setProcedures(list: Procedure[], enabled: boolean) {
  const ids = list.filter((p) => isOpen(p) !== enabled).map((p) => p.id)
  if (ids.length === 0) return
  busy.value = true
  message.value = await setForTenant(code, ids, enabled)
  busy.value = false
}

// ----- Tab Tài khoản quản lý: lãnh đạo xã (cấp lại mật khẩu tạm, khóa / mở, thêm lãnh đạo) -----
const leadersApi = useLeaders(code)
const { leaders, loading: leadersLoading, error: leadersError } = leadersApi
const issued = ref<IssuedPassword | null>(null)
const showLeaderForm = ref(false)
const leaderForm = reactive({ username: '', fullName: '', email: '' })
watch(tab, (t) => {
  if (t === 'tai-khoan') leadersApi.load()
})

async function addLeader() {
  issued.value = (await leadersApi.add(leaderForm.username, leaderForm.fullName, leaderForm.email)) ?? null
  if (issued.value) {
    Object.assign(leaderForm, { username: '', fullName: '', email: '' })
    showLeaderForm.value = false
  }
}

async function resetLeader(l: Leader) {
  if (!window.confirm(t('tenant.confirmReset', { name: l.username }))) return
  issued.value = (await leadersApi.resetPassword(l)) ?? null
}

async function toggleLeader(l: Leader) {
  if (!window.confirm(t(l.enabled ? 'tenant.confirmLockAccount' : 'tenant.confirmUnlockAccount', { name: l.username })))
    return
  await leadersApi.setEnabled(l, !l.enabled)
}

// ----- Gói nghiệp vụ: bật / tắt cho đơn vị (tắt không xóa dữ liệu của gói, bật lại là thấy lại) -----
async function toggleModule(name: string, title: string) {
  const on = has(code, name)
  if (on && !window.confirm(t('tenant.confirmModuleOff', { title, name: tenant.value?.name ?? '' }))) return
  busy.value = true
  message.value = await setModule(code, name, !on)
  busy.value = false
  if (!has(code, 'xa') && tab.value === 'thu-tuc') tab.value = 'tong-quan'
}

async function toggleTenant() {
  if (!tenant.value) return
  const key = tenant.value.status === 'active' ? 'tenants.confirmLock' : 'tenants.confirmUnlock'
  if (!window.confirm(t(key, { name: tenant.value.name }))) return
  message.value = await toggleLock(tenant.value)
}
</script>

<template>
  <section>
    <NuxtLink to="/xa" class="inline-flex items-center gap-1 text-sm font-semibold text-brand-700 hover:underline">
      <ArrowLeft class="h-4 w-4" aria-hidden="true" /> {{ t('tenants.title') }}
    </NuxtLink>

    <p v-if="!tenant && tenants.length" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-red-700">
      {{ t('tenant.notFound', { code }) }}
    </p>

    <template v-if="tenant">
      <div class="mt-3 flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold">{{ tenant.name }}</h1>
          <p class="mt-1 text-slate-600">
            {{ t('tenant.code', { code: tenant.code }) }} · {{ kindTitle(tenant.kind) }} ·
            <span :class="tenant.status === 'active' ? 'text-green-700' : 'text-slate-600'">
              {{ tenant.status === 'active' ? t('common.active') : t('common.locked') }}
            </span>
          </p>
        </div>
        <button
          type="button"
          class="inline-flex h-11 items-center gap-2 rounded-md border border-slate-300 px-4 font-semibold hover:bg-slate-100"
          @click="toggleTenant"
        >
          <component :is="tenant.status === 'active' ? Lock : Unlock" class="h-4 w-4" aria-hidden="true" />
          {{ tenant.status === 'active' ? t('tenant.lock') : t('tenant.unlock') }}
        </button>
      </div>

      <div role="tablist" :aria-label="t('tenant.tabs')" class="mt-6 flex gap-1 border-b border-slate-200">
        <button
          v-for="t in [
            { id: 'tong-quan', label: tr('tenant.tabOverview') },
            ...(usesXa
              ? [{ id: 'thu-tuc', label: tr('tenant.tabProcedures', { open: openTotal, total: procedures.length }) }]
              : []),
            ...tenantCatalogs.map((c) => ({ id: `dm:${c.module}/${c.name}`, label: c.title })),
            { id: 'tai-khoan', label: tr('tenant.tabAccounts') },
          ]"
          :key="t.id"
          type="button"
          role="tab"
          :aria-selected="tab === t.id"
          class="-mb-px border-b-2 px-4 py-2 text-sm font-semibold"
          :class="
            tab === t.id ? 'border-brand-700 text-brand-700' : 'border-transparent text-slate-600 hover:text-slate-900'
          "
          @click="tab = t.id"
        >
          {{ t.label }}
        </button>
      </div>

      <p
        v-if="message || loadError"
        role="alert"
        class="mt-4 rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700"
      >
        {{ message || loadError }}
      </p>

      <!-- Tổng quan -->
      <div v-if="tab === 'tong-quan'" class="mt-6 space-y-6">
        <div class="rounded-lg border border-slate-200 bg-white p-5">
          <h2 class="flex items-center gap-2 text-lg font-semibold">
            <Package class="h-5 w-5 text-brand-700" aria-hidden="true" /> {{ t('tenant.modules') }}
          </h2>
          <p class="mt-1 text-sm text-slate-600">
            {{ t('tenant.modulesHint', { kind: kindTitle(tenant.kind).toLowerCase() }) }}
          </p>
          <ul class="mt-3 divide-y divide-slate-200">
            <li v-for="m in tenantModules" :key="m.name" class="flex flex-wrap items-center justify-between gap-3 py-2">
              <b>{{ m.title }}</b>
              <button
                type="button"
                :disabled="busy"
                :aria-pressed="has(code, m.name)"
                class="inline-flex h-9 items-center rounded-md px-3 text-sm font-semibold disabled:opacity-60"
                :class="
                  has(code, m.name)
                    ? 'bg-green-100 text-green-800 hover:bg-green-200'
                    : 'border border-slate-300 hover:bg-slate-100'
                "
                @click="toggleModule(m.name, m.title)"
              >
                {{ has(code, m.name) ? t('tenant.moduleOn') : t('tenant.moduleOff') }}
              </button>
            </li>
            <li v-if="modules.length === 0" class="py-2 text-sm text-slate-500">{{ t('tenant.noModules') }}</li>
          </ul>
        </div>

        <dl class="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div v-if="usesXa" class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">{{ t('tenant.dossiers') }}</dt>
            <dd class="mt-1 text-2xl font-bold">{{ tenant.dossier_count ?? 0 }}</dd>
          </div>
          <div v-if="usesXa" class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">{{ t('tenant.openProcedures') }}</dt>
            <dd class="mt-1 text-2xl font-bold">{{ openTotal }} / {{ procedures.length }}</dd>
          </div>
          <div class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">{{ t('tenant.ledger') }}</dt>
            <dd class="mt-1 text-lg font-bold" :class="ledger?.ok === false ? 'text-red-700' : 'text-green-700'">
              <template v-if="ledger">
                {{ ledger.ok ? t('tenant.ledgerIntact') : t('tenant.ledgerBroken', { seq: ledger.broken_seq ?? '' }) }}
                <span class="block text-sm font-normal text-slate-500">{{
                  t('tenant.ledgerEntries', { n: ledger.entries })
                }}</span>
              </template>
              <template v-else>{{ t('tenant.ledgerEmpty') }}</template>
            </dd>
          </div>
          <div class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">{{ t('tenant.created') }}</dt>
            <dd class="mt-1 text-lg font-bold">{{ formatDateTime(tenant.created_at) }}</dd>
          </div>
        </dl>

        <div class="rounded-lg border border-slate-200 bg-white p-5">
          <h2 class="flex items-center gap-2 text-lg font-semibold">
            <Users class="h-5 w-5 text-brand-700" aria-hidden="true" /> {{ t('tenant.staff') }}
          </h2>
          <ul class="mt-2 list-disc space-y-1 pl-5 text-sm text-slate-700">
            <li>
              {{ t('tenant.staffAdminOnly') }} <b>{{ t('tenant.staffLeader') }}</b> {{ t('tenant.staffAdminTab') }}
              <button type="button" class="font-semibold text-brand-700 hover:underline" @click="tab = 'tai-khoan'">
                {{ t('tenant.tabAccounts') }}</button
              >.
            </li>
            <li v-if="usesXa">
              {{ t('tenant.staffXa') }}
            </li>
            <li v-else>{{ t('tenant.staffOther') }}</li>
            <li>
              {{ t('tenant.staffPrivacy') }}
            </li>
          </ul>
          <div class="mt-4 flex flex-wrap gap-2">
            <a
              v-if="usesXa"
              :href="communeUrl"
              target="_blank"
              rel="noopener"
              class="inline-flex h-10 items-center gap-2 rounded-md bg-brand-700 px-4 text-sm font-semibold text-white hover:bg-brand-800"
            >
              {{ t('tenant.openCommune') }} <ExternalLink class="h-4 w-4" aria-hidden="true" />
            </a>
            <a
              :href="`${config.keycloakPublicUrl}/admin/master/console/#/communeos/users`"
              target="_blank"
              rel="noopener"
              class="inline-flex h-10 items-center gap-2 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100"
            >
              {{ t('tenant.keycloak') }} <ExternalLink class="h-4 w-4" aria-hidden="true" />
            </a>
          </div>
        </div>

        <p class="flex items-center gap-2 text-sm text-slate-500">
          <ShieldCheck class="h-4 w-4" aria-hidden="true" />
          {{ t('tenant.lockedNote') }}<template v-if="usesXa">{{ t('tenant.lockedNoteXa') }}</template
          >.
        </p>
      </div>

      <!-- Tài khoản quản lý: lãnh đạo xã -->
      <div v-else-if="tab === 'tai-khoan'" class="mt-6 space-y-4">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <p class="text-sm text-slate-600">
            {{ t('tenant.leadersHint') }}
          </p>
          <button
            type="button"
            class="inline-flex h-10 items-center gap-2 rounded-md bg-brand-700 px-4 text-sm font-semibold text-white hover:bg-brand-800"
            @click="showLeaderForm = !showLeaderForm"
          >
            <Plus class="h-4 w-4" aria-hidden="true" /> {{ t('tenant.addLeader') }}
          </button>
        </div>

        <form
          v-if="showLeaderForm"
          class="rounded-lg border border-slate-200 bg-white p-4"
          novalidate
          @submit.prevent="addLeader"
        >
          <div class="grid gap-4 md:grid-cols-3">
            <div>
              <label for="new-leader-username" class="block text-sm font-medium">{{ t('tenants.username') }}</label>
              <input
                id="new-leader-username"
                v-model.trim="leaderForm.username"
                type="text"
                autocomplete="off"
                autocapitalize="none"
                spellcheck="false"
                class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
              />
            </div>
            <div>
              <label for="new-leader-name" class="block text-sm font-medium">{{ t('tenants.fullName') }}</label>
              <input
                id="new-leader-name"
                v-model="leaderForm.fullName"
                type="text"
                autocomplete="off"
                class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
              />
            </div>
            <div>
              <label for="new-leader-email" class="block text-sm font-medium"
                >Email <span class="font-normal text-slate-500">{{ t('tenants.optional') }}</span></label
              >
              <input
                id="new-leader-email"
                v-model.trim="leaderForm.email"
                type="email"
                autocomplete="off"
                class="mt-1 h-11 w-full rounded-md border border-slate-300 px-3"
              />
            </div>
          </div>
          <div class="mt-4 flex gap-2">
            <button
              type="submit"
              class="h-10 rounded-md bg-brand-700 px-4 text-sm font-semibold text-white hover:bg-brand-800"
            >
              {{ t('tenant.createAccount') }}
            </button>
            <button
              type="button"
              class="h-10 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100"
              @click="showLeaderForm = false"
            >
              {{ t('common.cancel') }}
            </button>
          </div>
        </form>

        <p v-if="leadersError" role="alert" class="rounded-md bg-red-50 px-3 py-2 text-sm font-medium text-red-700">
          {{ leadersError }}
        </p>
        <IssuedPasswordNotice v-if="issued" :issued="issued" @close="issued = null" />

        <div class="overflow-x-auto rounded-lg border border-slate-200 bg-white">
          <table class="w-full min-w-[640px] text-left text-sm">
            <thead class="bg-slate-100 text-slate-700">
              <tr>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenant.colLeader') }}</th>
                <th scope="col" class="px-4 py-3 font-semibold">Email</th>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenants.colStatus') }}</th>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenants.colCreated') }}</th>
                <th scope="col" class="px-4 py-3 text-right font-semibold">{{ t('tenants.colActions') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="l in leaders" :key="l.id" class="border-t border-slate-200">
                <td class="px-4 py-3">
                  <span class="font-semibold">{{
                    [l.lastName, l.firstName].filter(Boolean).join(' ') || l.username
                  }}</span>
                  <span class="block font-mono text-xs text-slate-500">{{ l.username }}</span>
                </td>
                <td class="px-4 py-3">{{ l.email ?? '—' }}</td>
                <td class="px-4 py-3">
                  <span
                    class="inline-flex rounded-full px-2.5 py-1 text-xs font-semibold"
                    :class="
                      !l.enabled
                        ? 'bg-slate-200 text-slate-700'
                        : l.mustChangePassword
                          ? 'bg-amber-100 text-amber-900'
                          : 'bg-green-100 text-green-800'
                    "
                  >
                    {{
                      !l.enabled
                        ? t('common.locked')
                        : l.mustChangePassword
                          ? t('tenant.leaderPending')
                          : t('common.active')
                    }}
                  </span>
                </td>
                <td class="px-4 py-3 whitespace-nowrap">{{ formatDateTime(l.createdAt) }}</td>
                <td class="px-4 py-3 text-right whitespace-nowrap">
                  <button
                    type="button"
                    class="mr-2 inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                    @click="resetLeader(l)"
                  >
                    <KeyRound class="h-4 w-4" aria-hidden="true" /> {{ t('tenant.resetPassword') }}
                  </button>
                  <button
                    type="button"
                    class="inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                    @click="toggleLeader(l)"
                  >
                    <component :is="l.enabled ? Lock : Unlock" class="h-4 w-4" aria-hidden="true" />
                    {{ l.enabled ? t('tenants.lock') : t('tenants.unlock') }}
                  </button>
                </td>
              </tr>
              <tr v-if="leadersLoading && leaders.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">{{ t('tenants.loading') }}</td>
              </tr>
              <tr v-else-if="leaders.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">
                  {{ t('tenant.noLeaders') }}
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <!-- Danh mục của gói (trang dựng sẵn): bật, tắt từng mục cho đơn vị này -->
      <div v-else-if="catalogTab" class="mt-6">
        <p class="text-sm text-slate-600">{{ catalogTab.description }}</p>
        <div class="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white">
          <table class="w-full min-w-[560px] text-left text-sm">
            <thead class="bg-slate-100 text-slate-700">
              <tr>
                <th
                  v-for="f in catalogTab.fields.filter((x) => x.type !== 'boolean').slice(0, 3)"
                  :key="f.name"
                  scope="col"
                  class="whitespace-nowrap px-4 py-3 font-semibold"
                >
                  {{ f.label }}
                </th>
                <th scope="col" class="whitespace-nowrap px-4 py-3 text-right font-semibold">
                  {{ t('tenant.catalogUse') }}
                </th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="r in catalogRows" :key="String(r[catalogTab.key])" class="border-t border-slate-200">
                <td
                  v-for="f in catalogTab.fields.filter((x) => x.type !== 'boolean').slice(0, 3)"
                  :key="f.name"
                  class="px-4 py-3"
                >
                  {{ r[f.name] ?? '—' }}
                </td>
                <td class="px-4 py-3 text-right">
                  <ToggleSwitch
                    :model-value="((r.enabled_tenants as string[]) ?? []).includes(code)"
                    :disabled="busy"
                    :label="t('tenant.catalogToggle', { item: String(r[catalogTab.key]), name: tenant.name })"
                    @update:model-value="setCatalogItem(String(r[catalogTab.key]), $event)"
                  />
                </td>
              </tr>
              <tr v-if="!catalogRows.length">
                <td colspan="4" class="px-4 py-8 text-center text-slate-500">{{ t('tenant.catalogEmpty') }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <!-- Thủ tục -->
      <div v-else class="mt-6">
        <div class="flex flex-wrap items-center gap-3">
          <label class="relative block w-full max-w-xs">
            <span class="sr-only">{{ t('tenant.searchProcedure') }}</span>
            <Search class="pointer-events-none absolute left-3 top-3 h-5 w-5 text-slate-400" aria-hidden="true" />
            <input
              v-model="query"
              type="search"
              :placeholder="t('tenant.searchPlaceholder')"
              class="h-11 w-full rounded-md border border-slate-300 pl-10 pr-3"
            />
          </label>
          <label class="flex items-center gap-2 text-sm">
            {{ t('tenant.field') }}
            <select v-model="category" class="h-11 rounded-md border border-slate-300 px-3">
              <option value="">{{ t('tenants.all') }}</option>
              <option v-for="c in categories" :key="c" :value="c">{{ c }}</option>
            </select>
          </label>
          <label class="flex items-center gap-2 text-sm">
            {{ t('tenant.show') }}
            <select v-model="show" class="h-11 rounded-md border border-slate-300 px-3">
              <option value="all">{{ t('tenants.all') }}</option>
              <option value="open">{{ t('tenant.showOpen') }}</option>
              <option value="closed">{{ t('tenant.showClosed') }}</option>
            </select>
          </label>
          <div class="ml-auto flex gap-2">
            <button
              type="button"
              :disabled="busy"
              class="h-11 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100 disabled:opacity-50"
              @click="setProcedures(visible, true)"
            >
              {{ t('tenant.openAll', { n: visible.filter((p) => !isOpen(p)).length }) }}
            </button>
            <button
              type="button"
              :disabled="busy"
              class="h-11 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100 disabled:opacity-50"
              @click="setProcedures(visible, false)"
            >
              {{ t('tenant.closeAll', { n: visible.filter(isOpen).length }) }}
            </button>
          </div>
        </div>
        <p class="mt-2 text-sm text-slate-500">
          {{ t('tenant.bulkHint') }}
        </p>

        <div class="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white">
          <table class="w-full min-w-[640px] text-left text-sm">
            <thead class="bg-slate-100 text-slate-700">
              <tr>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenant.colProcedure') }}</th>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenant.field') }}</th>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenant.colDeadline') }}</th>
                <th scope="col" class="px-4 py-3 font-semibold">{{ t('tenant.colVersion') }}</th>
                <th scope="col" class="px-4 py-3 text-right font-semibold">{{ t('tenant.colOpenHere') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="p in visible" :key="p.id" class="border-t border-slate-200">
                <td class="px-4 py-3">
                  <NuxtLink :to="`/thu-tuc/${p.id}`" class="font-semibold text-brand-700 hover:underline">{{
                    p.title
                  }}</NuxtLink>
                </td>
                <td class="px-4 py-3">{{ p.category }}</td>
                <td class="px-4 py-3 whitespace-nowrap">{{ t('tenant.days', { n: p.sla_days }) }}</td>
                <td class="px-4 py-3">{{ p.version }}</td>
                <td class="px-4 py-3 text-right">
                  <ToggleSwitch
                    :model-value="isOpen(p)"
                    :disabled="busy"
                    :label="t('tenant.procedureToggle', { title: p.title, name: tenant.name })"
                    @update:model-value="setProcedures([p], $event)"
                  />
                </td>
              </tr>
              <tr v-if="visible.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">{{ t('tenant.noProcedureMatch') }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p class="mt-3 flex items-center gap-2 text-sm text-slate-500">
          <FileText class="h-4 w-4" aria-hidden="true" />
          {{ t('tenant.closeNote') }}
        </p>
      </div>
    </template>
  </section>
</template>
