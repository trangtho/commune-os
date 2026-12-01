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
  if (!window.confirm(`Cấp mật khẩu tạm mới cho ${l.username}? Mật khẩu cũ sẽ không dùng được nữa.`)) return
  issued.value = (await leadersApi.resetPassword(l)) ?? null
}

async function toggleLeader(l: Leader) {
  const action = l.enabled ? 'khóa' : 'mở khóa'
  if (!window.confirm(`Bạn chắc chắn muốn ${action} tài khoản ${l.username}?`)) return
  await leadersApi.setEnabled(l, !l.enabled)
}

// ----- Gói nghiệp vụ: bật / tắt cho đơn vị (tắt không xóa dữ liệu của gói, bật lại là thấy lại) -----
async function toggleModule(name: string, title: string) {
  const on = has(code, name)
  if (
    on &&
    !window.confirm(
      `Tắt gói "${title}" cho ${tenant.value?.name}? Người của đơn vị sẽ không dùng được chức năng của gói này; dữ liệu vẫn giữ, bật lại là thấy lại.`,
    )
  )
    return
  busy.value = true
  message.value = await setModule(code, name, !on)
  busy.value = false
  if (!has(code, 'xa') && tab.value === 'thu-tuc') tab.value = 'tong-quan'
}

async function toggleTenant() {
  if (!tenant.value) return
  const action = tenant.value.status === 'active' ? 'khóa' : 'mở khóa'
  if (!window.confirm(`Bạn chắc chắn muốn ${action} ${tenant.value.name}?`)) return
  message.value = await toggleLock(tenant.value)
}
</script>

<template>
  <section>
    <NuxtLink to="/xa" class="inline-flex items-center gap-1 text-sm font-semibold text-brand-700 hover:underline">
      <ArrowLeft class="h-4 w-4" aria-hidden="true" /> Đơn vị
    </NuxtLink>

    <p v-if="!tenant && tenants.length" class="mt-6 rounded-md bg-red-50 px-3 py-2 text-red-700">
      Không tìm thấy đơn vị có mã "{{ code }}".
    </p>

    <template v-if="tenant">
      <div class="mt-3 flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 class="text-2xl font-bold">{{ tenant.name }}</h1>
          <p class="mt-1 text-slate-600">
            Mã đơn vị {{ tenant.code }} · {{ kindTitle(tenant.kind) }} ·
            <span :class="tenant.status === 'active' ? 'text-green-700' : 'text-slate-600'">
              {{ tenant.status === 'active' ? 'Đang hoạt động' : 'Đã khóa' }}
            </span>
          </p>
        </div>
        <button
          type="button"
          class="inline-flex h-11 items-center gap-2 rounded-md border border-slate-300 px-4 font-semibold hover:bg-slate-100"
          @click="toggleTenant"
        >
          <component :is="tenant.status === 'active' ? Lock : Unlock" class="h-4 w-4" aria-hidden="true" />
          {{ tenant.status === 'active' ? 'Khóa đơn vị' : 'Mở khóa đơn vị' }}
        </button>
      </div>

      <div role="tablist" aria-label="Thông tin đơn vị" class="mt-6 flex gap-1 border-b border-slate-200">
        <button
          v-for="t in [
            { id: 'tong-quan', label: 'Tổng quan' },
            ...(usesXa ? [{ id: 'thu-tuc', label: `Thủ tục (${openTotal}/${procedures.length})` }] : []),
            ...tenantCatalogs.map((c) => ({ id: `dm:${c.module}/${c.name}`, label: c.title })),
            { id: 'tai-khoan', label: 'Tài khoản quản lý' },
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
            <Package class="h-5 w-5 text-brand-700" aria-hidden="true" /> Gói nghiệp vụ
          </h2>
          <p class="mt-1 text-sm text-slate-600">
            Đơn vị chỉ dùng được chức năng của các gói đang bật; chỉ hiện gói dùng được cho loại đơn vị
            {{ kindTitle(tenant.kind).toLowerCase() }}. Tắt gói không xóa dữ liệu của gói.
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
                {{ has(code, m.name) ? 'Đang bật · Tắt' : 'Bật' }}
              </button>
            </li>
            <li v-if="modules.length === 0" class="py-2 text-sm text-slate-500">Lõi chưa cài gói nghiệp vụ nào.</li>
          </ul>
        </div>

        <dl class="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div v-if="usesXa" class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">Hồ sơ của xã</dt>
            <dd class="mt-1 text-2xl font-bold">{{ tenant.dossier_count ?? 0 }}</dd>
          </div>
          <div v-if="usesXa" class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">Thủ tục đang mở</dt>
            <dd class="mt-1 text-2xl font-bold">{{ openTotal }} / {{ procedures.length }}</dd>
          </div>
          <div class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">Sổ ghi nhận</dt>
            <dd class="mt-1 text-lg font-bold" :class="ledger?.ok === false ? 'text-red-700' : 'text-green-700'">
              <template v-if="ledger">
                {{ ledger.ok ? 'Nguyên vẹn' : `Bị sửa ở dòng ${ledger.broken_seq}` }}
                <span class="block text-sm font-normal text-slate-500">{{ ledger.entries }} mục</span>
              </template>
              <template v-else>Chưa có mục nào</template>
            </dd>
          </div>
          <div class="rounded-lg border border-slate-200 bg-white p-4">
            <dt class="text-sm text-slate-500">Ngày tạo</dt>
            <dd class="mt-1 text-lg font-bold">{{ formatDateTime(tenant.created_at) }}</dd>
          </div>
        </dl>

        <div class="rounded-lg border border-slate-200 bg-white p-5">
          <h2 class="flex items-center gap-2 text-lg font-semibold">
            <Users class="h-5 w-5 text-brand-700" aria-hidden="true" /> Tài khoản cán bộ
          </h2>
          <ul class="mt-2 list-disc space-y-1 pl-5 text-sm text-slate-700">
            <li>
              Quản trị hệ thống chỉ cấp tài khoản <b>lãnh đạo</b> của đơn vị, ở tab
              <button type="button" class="font-semibold text-brand-700 hover:underline" @click="tab = 'tai-khoan'">
                Tài khoản quản lý</button
              >.
            </li>
            <li v-if="usesXa">
              Lãnh đạo xã tự tạo, khóa và cấp lại mật khẩu cho cán bộ xử lý ở màn hình cán bộ xã (mục Nhân viên).
            </li>
            <li v-else>Lãnh đạo tự tạo, khóa và cấp lại mật khẩu cho nhân viên trong màn hình cán bộ.</li>
            <li>
              Quản trị hệ thống không đăng nhập thay cán bộ và không xem nội dung hồ sơ của dân; cách ly dữ liệu giữa
              các đơn vị được giữ ở cơ sở dữ liệu.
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
              Mở màn hình cán bộ xã <ExternalLink class="h-4 w-4" aria-hidden="true" />
            </a>
            <a
              :href="`${config.keycloakPublicUrl}/admin/master/console/#/communeos/users`"
              target="_blank"
              rel="noopener"
              class="inline-flex h-10 items-center gap-2 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100"
            >
              Quản lý tài khoản trong Keycloak <ExternalLink class="h-4 w-4" aria-hidden="true" />
            </a>
          </div>
        </div>

        <p class="flex items-center gap-2 text-sm text-slate-500">
          <ShieldCheck class="h-4 w-4" aria-hidden="true" />
          Đơn vị bị khóa thì người của đơn vị đó không xem được dữ liệu nào<template v-if="usesXa"
            >; người dân vẫn tra cứu được hồ sơ đã nộp</template
          >.
        </p>
      </div>

      <!-- Tài khoản quản lý: lãnh đạo xã -->
      <div v-else-if="tab === 'tai-khoan'" class="mt-6 space-y-4">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <p class="text-sm text-slate-600">
            Lãnh đạo xã đăng nhập Cổng cán bộ xã, tự tạo và quản lý tài khoản cán bộ xử lý của xã. Tài khoản mới hoặc
            vừa cấp lại mật khẩu phải đổi mật khẩu khi đăng nhập lần đầu.
          </p>
          <button
            type="button"
            class="inline-flex h-10 items-center gap-2 rounded-md bg-brand-700 px-4 text-sm font-semibold text-white hover:bg-brand-800"
            @click="showLeaderForm = !showLeaderForm"
          >
            <Plus class="h-4 w-4" aria-hidden="true" /> Thêm lãnh đạo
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
              <label for="new-leader-username" class="block text-sm font-medium">Tên đăng nhập</label>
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
              <label for="new-leader-name" class="block text-sm font-medium">Họ và tên</label>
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
                >Email <span class="font-normal text-slate-500">(không bắt buộc)</span></label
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
              Tạo tài khoản
            </button>
            <button
              type="button"
              class="h-10 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100"
              @click="showLeaderForm = false"
            >
              Hủy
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
                <th scope="col" class="px-4 py-3 font-semibold">Lãnh đạo xã</th>
                <th scope="col" class="px-4 py-3 font-semibold">Email</th>
                <th scope="col" class="px-4 py-3 font-semibold">Trạng thái</th>
                <th scope="col" class="px-4 py-3 font-semibold">Ngày tạo</th>
                <th scope="col" class="px-4 py-3 text-right font-semibold">Thao tác</th>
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
                    {{ !l.enabled ? 'Đã khóa' : l.mustChangePassword ? 'Chờ đổi mật khẩu tạm' : 'Đang hoạt động' }}
                  </span>
                </td>
                <td class="px-4 py-3 whitespace-nowrap">{{ formatDateTime(l.createdAt) }}</td>
                <td class="px-4 py-3 text-right whitespace-nowrap">
                  <button
                    type="button"
                    class="mr-2 inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                    @click="resetLeader(l)"
                  >
                    <KeyRound class="h-4 w-4" aria-hidden="true" /> Cấp lại mật khẩu
                  </button>
                  <button
                    type="button"
                    class="inline-flex h-9 items-center gap-1 rounded-md border border-slate-300 px-3 font-medium hover:bg-slate-100"
                    @click="toggleLeader(l)"
                  >
                    <component :is="l.enabled ? Lock : Unlock" class="h-4 w-4" aria-hidden="true" />
                    {{ l.enabled ? 'Khóa' : 'Mở khóa' }}
                  </button>
                </td>
              </tr>
              <tr v-if="leadersLoading && leaders.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">Đang tải...</td>
              </tr>
              <tr v-else-if="leaders.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">
                  Xã chưa có lãnh đạo nào. Bấm "Thêm lãnh đạo".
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
                <th scope="col" class="whitespace-nowrap px-4 py-3 text-right font-semibold">Dùng ở đơn vị này</th>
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
                    :label="`Dùng ${r[catalogTab.key]} ở ${tenant.name}`"
                    @update:model-value="setCatalogItem(String(r[catalogTab.key]), $event)"
                  />
                </td>
              </tr>
              <tr v-if="!catalogRows.length">
                <td colspan="4" class="px-4 py-8 text-center text-slate-500">Danh mục chưa có mục nào.</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <!-- Thủ tục -->
      <div v-else class="mt-6">
        <div class="flex flex-wrap items-center gap-3">
          <label class="relative block w-full max-w-xs">
            <span class="sr-only">Tìm thủ tục</span>
            <Search class="pointer-events-none absolute left-3 top-3 h-5 w-5 text-slate-400" aria-hidden="true" />
            <input
              v-model="query"
              type="search"
              placeholder="Tìm theo mã hoặc tên"
              class="h-11 w-full rounded-md border border-slate-300 pl-10 pr-3"
            />
          </label>
          <label class="flex items-center gap-2 text-sm">
            Lĩnh vực
            <select v-model="category" class="h-11 rounded-md border border-slate-300 px-3">
              <option value="">Tất cả</option>
              <option v-for="c in categories" :key="c" :value="c">{{ c }}</option>
            </select>
          </label>
          <label class="flex items-center gap-2 text-sm">
            Hiển thị
            <select v-model="show" class="h-11 rounded-md border border-slate-300 px-3">
              <option value="all">Tất cả</option>
              <option value="open">Đang mở</option>
              <option value="closed">Chưa mở</option>
            </select>
          </label>
          <div class="ml-auto flex gap-2">
            <button
              type="button"
              :disabled="busy"
              class="h-11 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100 disabled:opacity-50"
              @click="setProcedures(visible, true)"
            >
              Mở tất cả ({{ visible.filter((p) => !isOpen(p)).length }})
            </button>
            <button
              type="button"
              :disabled="busy"
              class="h-11 rounded-md border border-slate-300 px-4 text-sm font-semibold hover:bg-slate-100 disabled:opacity-50"
              @click="setProcedures(visible, false)"
            >
              Tắt tất cả ({{ visible.filter(isOpen).length }})
            </button>
          </div>
        </div>
        <p class="mt-2 text-sm text-slate-500">
          "Mở tất cả" và "Tắt tất cả" chỉ áp dụng cho các thủ tục đang hiện theo bộ lọc.
        </p>

        <div class="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white">
          <table class="w-full min-w-[640px] text-left text-sm">
            <thead class="bg-slate-100 text-slate-700">
              <tr>
                <th scope="col" class="px-4 py-3 font-semibold">Thủ tục</th>
                <th scope="col" class="px-4 py-3 font-semibold">Lĩnh vực</th>
                <th scope="col" class="px-4 py-3 font-semibold">Hạn xử lý</th>
                <th scope="col" class="px-4 py-3 font-semibold">Phiên bản</th>
                <th scope="col" class="px-4 py-3 text-right font-semibold">Mở ở xã này</th>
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
                <td class="px-4 py-3 whitespace-nowrap">{{ p.sla_days }} ngày</td>
                <td class="px-4 py-3">{{ p.version }}</td>
                <td class="px-4 py-3 text-right">
                  <ToggleSwitch
                    :model-value="isOpen(p)"
                    :disabled="busy"
                    :label="`Mở thủ tục ${p.title} ở ${tenant.name}`"
                    @update:model-value="setProcedures([p], $event)"
                  />
                </td>
              </tr>
              <tr v-if="visible.length === 0">
                <td colspan="5" class="px-4 py-8 text-center text-slate-500">Không có thủ tục nào khớp bộ lọc.</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p class="mt-3 flex items-center gap-2 text-sm text-slate-500">
          <FileText class="h-4 w-4" aria-hidden="true" />
          Tắt một thủ tục chỉ chặn hồ sơ nộp mới; hồ sơ đã nộp vẫn được xử lý tiếp.
        </p>
      </div>
    </template>
  </section>
</template>
