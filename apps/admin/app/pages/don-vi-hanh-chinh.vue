<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
type Dataset = {
  dataset_id: string
  built: string
  law_date: string
  source: string
  source_url: string
  license: string
  counts: Record<string, { rows: number }>
  ward_types: Record<string, number>
  legacy_missing_code: number
  legacy_split_codes: number
  versions: { dataset_id: string; built: string }[]
}
type Province = { ma_tinh: string; ten_day_du: string; so_don_vi_cap_xa: number }
type Ward = {
  ma_xa: string
  ten: string
  ten_tinh: string
  ma_buu_chinh: string
  evidence?: { ten_xa_cu: string; pham_vi: string }[]
}
type Link = {
  tenant_code: string
  tenant_name: string
  status: string
  ma_xa: string | null
  ward_name: string | null
  province_name: string | null
  stale: boolean
}
type Result = { items: Ward[]; total?: number; candidate_count?: number; status?: string; truncated?: boolean }
const { lang } = useLang()
// Local page dictionary, using the same reactive language preference as the rest of the Admin Portal.
const labels = {
  title: ['Danh mục địa giới hành chính', 'Administrative units'],
  lead: [
    'Danh mục tham chiếu, tách biệt với các đơn vị đang vận hành. Không tự đổi nơi tiếp nhận hồ sơ.',
    'Reference catalog, separate from existing organizations. It does not change case intake routing.',
  ],
  source: ['Nguồn', 'Source'],
  built: ['Ngày dựng', 'Build date'],
  law: ['Văn bản đến', 'Documents up to'],
  provinces: ['Tỉnh / thành phố', 'Provinces / cities'],
  wards: ['Đơn vị cấp xã', 'Commune-level units'],
  mappings: ['Dòng đối chiếu', 'Mapping rows'],
  missing: ['Dòng thiếu mã xã cũ', 'Rows missing old code'],
  split: ['Mã cũ có nhiều đích', 'Old codes with multiple targets'],
  reload: ['Tải lại', 'Reload'],
  loading: ['Đang tải…', 'Loading…'],
  unavailable: [
    'Không tải được danh mục. Kiểm tra gói xã và kết nối hệ thống.',
    'Unable to load catalog. Check the commune package and system connection.',
  ],
  snapshot: ['Phiên bản dữ liệu', 'Dataset version'],
  active: ['Phiên bản đang dùng', 'Active version'],
  reference: [
    'Dữ liệu tham khảo; số dân là số liệu đề án sắp xếp, không phải điều tra dân số.',
    'Reference data; population figures come from reorganization proposals, not a census.',
  ],
  current: ['Tra cứu địa chỉ mới', 'Current address lookup'],
  legacy: ['Đối chiếu địa chỉ cũ', 'Old address mapping'],
  all: ['Toàn quốc', 'All provinces'],
  query: ['Tên, mã xã hoặc mã bưu chính', 'Name, ward code or postal code'],
  oldCode: ['Mã xã cũ', 'Old ward code'],
  oldName: ['Tên xã cũ đầy đủ', 'Full old ward name'],
  oldDistrict: ['Quận / huyện cũ', 'Old district'],
  oldProvince: ['Tỉnh cũ', 'Old province'],
  search: ['Tra cứu', 'Search'],
  results: ['Kết quả', 'Results'],
  postal: ['Mã bưu chính', 'Postal code'],
  choose: ['Chọn địa giới', 'Select ward'],
  previous: ['Trang trước', 'Previous'],
  next: ['Trang sau', 'Next'],
  not_found: ['Không tìm thấy', 'No match'],
  ambiguous: ['Nhiều đơn vị đích — cần xác nhận', 'Multiple candidates — confirmation required'],
  review_required: ['Đối chiếu cần kiểm tra', 'Mapping requires review'],
  single_candidate: ['Một gợi ý — vẫn cần xác nhận', 'One candidate — confirmation still required'],
  truncated: ['Thêm bộ lọc để thu hẹp kết quả.', 'Add filters to narrow the results.'],
  links: ['Liên kết đơn vị đang vận hành', 'Link existing organizations'],
  selectTenant: ['Chọn đơn vị', 'Select organization'],
  selected: ['Địa giới đã chọn', 'Selected ward'],
  none: ['Chưa chọn', 'None selected'],
  confirm: [
    'Tôi đã kiểm tra mã và địa giới. Đây chỉ là liên kết tham chiếu.',
    'I checked the code and ward. This is a reference link only.',
  ],
  save: ['Lưu liên kết', 'Save link'],
  unlink: ['Gỡ liên kết', 'Remove link'],
  saved: ['Đã lưu thay đổi.', 'Changes saved.'],
  failed: [
    'Không thực hiện được. Kiểm tra dữ liệu và quyền, tải lại nếu phiên bản đã đổi.',
    'Operation failed. Check data and permissions; reload if the version changed.',
  ],
  tenant: ['Đơn vị', 'Organization'],
  ward: ['Địa giới', 'Ward'],
  stale: ['Cần xác nhận lại phiên bản', 'Version needs reconfirmation'],
  unlinked: ['Chưa liên kết', 'Not linked'],
  locked: ['Đã khóa', 'Locked'],
  currentLink: ['Đã liên kết', 'Linked'],
  history: [
    'Phiên bản cũ chỉ được tra cứu, không dùng để lưu liên kết.',
    'Historical snapshots are read-only for linking.',
  ],
} as const
function t(key: keyof typeof labels) {
  return labels[key][lang.value === 'en' ? 1 : 0]
}
const summaryCards = [
  ['provinces', 'tinh'],
  ['wards', 'xa'],
  ['mappings', 'xa-cu-moi'],
] as const
const { api } = useApi()
const info = ref<Dataset | null>(null)
const provinces = ref<Province[]>([])
const links = ref<Link[]>([])
const version = ref('')
const province = ref('')
const query = ref('')
const mode = ref<'current' | 'legacy'>('current')
const oldCode = ref('')
const oldName = ref('')
const oldDistrict = ref('')
const oldProvince = ref('')
const result = ref<Result | null>(null)
const selected = ref<Ward | null>(null)
const tenant = ref('')
const confirmed = ref(false)
const offset = ref(0)
const busy = ref(false)
const notice = ref<'unavailable' | 'failed' | 'saved' | null>(null)
const statusText = computed(() => {
  const status = result.value?.status
  return status === 'not_found' ||
    status === 'ambiguous' ||
    status === 'review_required' ||
    status === 'single_candidate'
    ? t(status)
    : ''
})
const activeVersion = computed(() => info.value?.dataset_id === version.value)
const tenantLink = computed(() => links.value.find((l) => l.tenant_code === tenant.value))
const candidates = computed(() =>
  selected.value
    ? links.value.filter((l) => l.status === 'active' && !l.stale && l.ma_xa === selected.value?.ma_xa)
    : [],
)
const number = (n: number) => n.toLocaleString(lang.value === 'en' ? 'en-US' : 'vi-VN')
async function rpc<T>(name: string, body: Record<string, unknown> = {}) {
  return api<T>(`/rpc/${name}`, { method: 'POST', body })
}
async function load() {
  if (busy.value) return
  busy.value = true
  notice.value = null
  info.value = null
  selected.value = null
  result.value = null
  links.value = []
  tenant.value = ''
  confirmed.value = false
  try {
    const d = await rpc<Dataset>('administrative_dataset_info')
    const [p, l] = await Promise.all([
      rpc<{ items: Province[] }>('administrative_provinces', { p_version: d.dataset_id }),
      rpc<{ items: Link[] }>('administrative_tenant_links'),
    ])
    info.value = d
    version.value = d.dataset_id
    provinces.value = p.items
    links.value = l.items
  } catch {
    notice.value = 'unavailable'
  } finally {
    busy.value = false
  }
}
async function changeVersion() {
  if (busy.value || !info.value) return
  busy.value = true
  province.value = ''
  provinces.value = []
  try {
    provinces.value = (await rpc<{ items: Province[] }>('administrative_provinces', { p_version: version.value })).items
  } catch {
    notice.value = 'failed'
  } finally {
    busy.value = false
  }
}
async function search(next = 0) {
  if (busy.value || !info.value) return
  busy.value = true
  notice.value = null
  selected.value = null
  confirmed.value = false
  result.value = null
  offset.value = next
  try {
    result.value =
      mode.value === 'current'
        ? await rpc<Result>('administrative_wards', {
            p_province: province.value || null,
            p_query: query.value || null,
            p_limit: 30,
            p_offset: next,
            p_version: version.value,
          })
        : await rpc<Result>('administrative_resolve_address', {
            p_old_code: oldCode.value.trim() || null,
            p_old_name: oldName.value.trim() || null,
            p_old_district: oldDistrict.value.trim() || null,
            p_old_province: oldProvince.value.trim() || null,
            p_version: version.value,
          })
  } catch {
    notice.value = 'failed'
  } finally {
    busy.value = false
  }
}
async function save(ward: string | null) {
  if (busy.value || !activeVersion.value || !confirmed.value || tenantLink.value?.status !== 'active') return
  busy.value = true
  notice.value = null
  confirmed.value = false
  try {
    await rpc('administrative_link_tenant', { p_tenant: tenant.value, p_ward: ward, p_version: version.value })
    links.value = (await rpc<{ items: Link[] }>('administrative_tenant_links')).items
    notice.value = 'saved'
  } catch {
    notice.value = 'failed'
  } finally {
    busy.value = false
  }
}
watch([version, mode, province, query, oldCode, oldName, oldDistrict, oldProvince], () => {
  result.value = null
  selected.value = null
  offset.value = 0
})
watch([selected, tenant], () => (confirmed.value = false))
onMounted(load)
</script>
<template>
  <section class="space-y-5">
    <h1 class="text-2xl font-bold">{{ t('title') }}</h1>
    <p class="text-sm text-slate-600">{{ t('lead') }}</p>
    <button type="button" class="rounded border px-3 py-2" :disabled="busy" @click="load">{{ t('reload') }}</button>
    <p v-if="busy" role="status">{{ t('loading') }}</p>
    <p v-if="notice" :class="notice === 'saved' ? 'text-green-700' : 'text-red-700'" role="status">{{ t(notice) }}</p>
    <template v-if="info">
      <p class="text-xs text-slate-600">
        {{ t('source') }}:
        <a :href="info.source_url" rel="noopener noreferrer" target="_blank" class="underline">{{ info.source }}</a> ·
        {{ info.license }} · {{ t('built') }} {{ info.built }} · {{ t('law') }} {{ info.law_date }} · Thang Le Quoc
        (MIT)
      </p>
      <div class="grid gap-3 sm:grid-cols-3">
        <div v-for="[label, key] in summaryCards" :key="key" class="rounded border bg-white p-4">
          <p class="text-sm text-slate-600">{{ t(label) }}</p>
          <p class="text-2xl font-bold">{{ number(info.counts[key].rows) }}</p>
        </div>
      </div>
      <p class="text-sm text-slate-600">
        {{ t('missing') }}: {{ number(info.legacy_missing_code) }} · {{ t('split') }}:
        {{ number(info.legacy_split_codes) }}
      </p>
      <p class="text-sm text-slate-600">{{ t('reference') }}</p>
      <fieldset :disabled="busy" class="space-y-3 rounded-lg border bg-white p-4">
        <legend class="font-semibold">{{ t('search') }}</legend>
        <label class="block text-sm"
          >{{ t('snapshot')
          }}<select v-model="version" class="mt-1 block w-full rounded border p-2" @change="changeVersion">
            <option v-for="v in info.versions" :key="v.dataset_id" :value="v.dataset_id">
              {{ v.built }} · {{ v.dataset_id.slice(0, 12) }} {{ v.dataset_id === info.dataset_id ? t('active') : '' }}
            </option>
          </select></label
        >
        <label class="mr-4"><input v-model="mode" type="radio" value="current" /> {{ t('current') }}</label>
        <label><input v-model="mode" type="radio" value="legacy" /> {{ t('legacy') }}</label>
        <template v-if="mode === 'current'">
          <label class="block text-sm"
            >{{ t('provinces')
            }}<select v-model="province" class="mt-1 block w-full rounded border p-2">
              <option value="">{{ t('all') }}</option>
              <option v-for="p in provinces" :key="p.ma_tinh" :value="p.ma_tinh">
                {{ p.ten_day_du }} ({{ p.so_don_vi_cap_xa }})
              </option>
            </select></label
          >
          <label class="block text-sm"
            >{{ t('query')
            }}<input v-model="query" type="search" maxlength="120" class="mt-1 block w-full rounded border p-2"
          /></label>
        </template>
        <div v-else class="grid gap-3 sm:grid-cols-2">
          <label class="block text-sm"
            >{{ t('oldCode') }}<input v-model="oldCode" maxlength="5" class="mt-1 block w-full rounded border p-2"
          /></label>
          <label class="block text-sm"
            >{{ t('oldName') }}<input v-model="oldName" maxlength="120" class="mt-1 block w-full rounded border p-2"
          /></label>
          <label class="block text-sm"
            >{{ t('oldDistrict')
            }}<input v-model="oldDistrict" maxlength="120" class="mt-1 block w-full rounded border p-2"
          /></label>
          <label class="block text-sm"
            >{{ t('oldProvince')
            }}<input v-model="oldProvince" maxlength="120" class="mt-1 block w-full rounded border p-2"
          /></label>
        </div>
        <button
          type="button"
          class="rounded border px-3 py-2"
          :disabled="mode === 'legacy' && !oldCode.trim() && !oldName.trim()"
          @click="search()"
        >
          {{ t('search') }}
        </button>
      </fieldset>
      <div v-if="result" class="space-y-2" aria-live="polite">
        <p class="font-semibold">{{ t('results') }}: {{ number(result.total ?? result.candidate_count ?? 0) }}</p>
        <p v-if="statusText">{{ statusText }}</p>
        <p v-if="result.truncated">{{ t('truncated') }}</p>
        <article v-for="w in result.items" :key="w.ma_xa" class="rounded border bg-white p-3">
          <p class="font-semibold">{{ w.ten }}, {{ w.ten_tinh }} · {{ w.ma_xa }}</p>
          <p class="text-sm">{{ t('postal') }}: {{ w.ma_buu_chinh }}</p>
          <ul v-if="w.evidence" class="list-disc pl-5 text-sm">
            <li v-for="(e, i) in w.evidence" :key="i">{{ e.ten_xa_cu }} · {{ e.pham_vi }}</li>
          </ul>
          <button type="button" class="mt-2 rounded border px-3 py-1" :disabled="busy" @click="selected = w">
            {{ t('choose') }}
          </button>
        </article>
        <div v-if="mode === 'current'" class="flex gap-2">
          <button
            type="button"
            class="rounded border px-3 py-1"
            :disabled="busy || offset === 0"
            @click="search(offset - 30)"
          >
            {{ t('previous') }}</button
          ><button
            type="button"
            class="rounded border px-3 py-1"
            :disabled="busy || offset + 30 >= (result.total || 0)"
            @click="search(offset + 30)"
          >
            {{ t('next') }}
          </button>
        </div>
      </div>
      <fieldset :disabled="busy || !activeVersion" class="space-y-3 rounded-lg border bg-white p-4">
        <legend class="font-semibold">{{ t('links') }}</legend>
        <p v-if="!activeVersion">{{ t('history') }}</p>
        <p>
          {{ t('selected') }}:
          <strong>{{ selected ? `${selected.ten}, ${selected.ten_tinh} (${selected.ma_xa})` : t('none') }}</strong>
        </p>
        <p v-if="candidates.length" class="text-sm">
          {{ t('currentLink') }}: {{ candidates.map((c) => c.tenant_name).join(', ') }}
        </p>
        <label class="block text-sm"
          >{{ t('selectTenant')
          }}<select v-model="tenant" class="mt-1 block w-full rounded border p-2">
            <option value="">{{ t('none') }}</option>
            <option v-for="l in links.filter((l) => l.status === 'active')" :key="l.tenant_code" :value="l.tenant_code">
              {{ l.tenant_name }} ({{ l.tenant_code }}) · {{ l.ma_xa || t('unlinked') }}
            </option>
          </select></label
        >
        <label class="block text-sm"><input v-model="confirmed" type="checkbox" /> {{ t('confirm') }}</label>
        <div class="flex flex-wrap gap-2">
          <button
            type="button"
            class="rounded border px-3 py-2"
            :disabled="!tenant || !selected || !confirmed"
            @click="save(selected?.ma_xa ?? null)"
          >
            {{ t('save') }}</button
          ><button
            type="button"
            class="rounded border px-3 py-2"
            :disabled="!tenantLink?.ma_xa || !confirmed"
            @click="save(null)"
          >
            {{ t('unlink') }}
          </button>
        </div>
      </fieldset>
      <div class="overflow-x-auto rounded border bg-white">
        <table class="w-full text-left text-sm">
          <thead>
            <tr>
              <th class="p-3">{{ t('tenant') }}</th>
              <th class="p-3">{{ t('ward') }}</th>
              <th class="p-3">{{ t('snapshot') }}</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="l in links" :key="l.tenant_code" class="border-t">
              <td class="p-3">
                {{ l.tenant_name }} ({{ l.tenant_code }}) {{ l.status === 'locked' ? t('locked') : '' }}
              </td>
              <td class="p-3">{{ l.ma_xa ? `${l.ward_name}, ${l.province_name} (${l.ma_xa})` : t('unlinked') }}</td>
              <td class="p-3">{{ l.stale ? t('stale') : l.ma_xa ? t('active') : '—' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </template>
  </section>
</template>
