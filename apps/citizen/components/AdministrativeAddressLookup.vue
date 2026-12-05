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
}
type Province = { ma_tinh: string; ten_day_du: string; so_don_vi_cap_xa: number }
type Ward = {
  ma_xa: string
  ten: string
  ten_tinh: string
  ma_buu_chinh: string
  nghi_quyet: string
  evidence?: { pham_vi: string; ten_xa_cu: string; quan_huyen_cu: string | null; tinh_cu: string | null }[]
}
type Result = { items: Ward[]; total?: number; candidate_count?: number; status?: string; truncated?: boolean }
const props = defineProps<{ profile?: boolean }>()
const emit = defineEmits<{ choose: [address: string] }>()
const data = ref<Dataset | null>(null)
const provinces = ref<Province[]>([])
const province = ref('')
const query = ref('')
const oldCode = ref('')
const oldName = ref('')
const oldDistrict = ref('')
const oldProvince = ref('')
const mode = ref<'current' | 'legacy'>('current')
const result = ref<Result | null>(null)
const offset = ref(0)
const selected = ref<Ward | null>(null)
const detail = ref('')
const busy = ref(false)
const error = ref('')
const notice = ref('')
const composer = ref<HTMLElement | null>(null)
const detailInput = ref<HTMLInputElement | null>(null)
// Khung soạn nằm dưới danh sách kết quả: chọn xong thì báo, cuộn tới khung và đưa con trỏ vào ô số nhà.
async function choose(w: Ward) {
  selected.value = w
  notice.value = `Đã chọn ${w.ten}, ${w.ten_tinh}. Nhập số nhà, đường ở khung soạn địa chỉ bên dưới.`
  await nextTick()
  composer.value?.scrollIntoView({ behavior: 'smooth', block: 'center' })
  detailInput.value?.focus({ preventScroll: true })
}
async function copyAddress() {
  try {
    await navigator.clipboard.writeText(address.value)
    notice.value = 'Đã sao chép địa chỉ.'
  } catch {
    notice.value = 'Trình duyệt không cho sao chép tự động; hãy chọn chữ trong ô địa chỉ rồi sao chép.'
  }
}
function useAddress() {
  emit('choose', address.value)
  notice.value = 'Đã đưa địa chỉ vào ô Địa chỉ của hồ sơ. Kiểm tra lại rồi bấm Lưu.'
}
const address = computed(() =>
  selected.value ? [detail.value.trim(), selected.value.ten, selected.value.ten_tinh].filter(Boolean).join(', ') : '',
)
const messages: Record<string, string> = {
  not_found: 'Không tìm thấy đơn vị phù hợp.',
  ambiguous: 'Có nhiều đơn vị đích; cần xác nhận địa chỉ cụ thể.',
  review_required: 'Phạm vi đối chiếu chưa đủ chắc chắn; cần kiểm tra.',
  single_candidate: 'Có một đơn vị gợi ý; vẫn cần xác nhận.',
}
const statusText = computed(() => messages[result.value?.status || ''] || '')
const url = '/api/open-data/administrative'
async function initialize() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  data.value = null
  provinces.value = []
  result.value = null
  selected.value = null
  notice.value = ''
  try {
    const info = await $fetch<Dataset>(url)
    const list = await $fetch<{ items: Province[] }>(url, { query: { kind: 'provinces', version: info.dataset_id } })
    data.value = info
    provinces.value = list.items
  } catch {
    error.value = 'Chưa tải được danh mục địa giới. Kiểm tra gói xã và kết nối hệ thống.'
  } finally {
    busy.value = false
  }
}
async function search(next = 0) {
  if (busy.value || !data.value) return
  busy.value = true
  error.value = ''
  result.value = null
  selected.value = null
  notice.value = ''
  offset.value = next
  try {
    const filters =
      mode.value === 'current'
        ? { kind: 'wards', province: province.value, q: query.value, offset: next }
        : {
            kind: 'legacy',
            code: oldCode.value,
            name: oldName.value,
            district: oldDistrict.value,
            oldProvince: oldProvince.value,
          }
    result.value = await $fetch<Result>(url, { query: { ...filters, version: data.value.dataset_id } })
  } catch {
    error.value = 'Không tra cứu được. Kiểm tra mã, tên và kết nối rồi thử lại.'
  } finally {
    busy.value = false
  }
}
// A changed filter invalidates the previous result and selection, including during pagination.
watch([mode, province, query, oldCode, oldName, oldDistrict, oldProvince], () => {
  result.value = null
  selected.value = null
  notice.value = ''
  offset.value = 0
})
onMounted(initialize)
</script>
<template>
  <section class="panel space-y-4 p-4 sm:p-6">
    <h2 class="text-xl font-black">Tra cứu địa giới và mã bưu chính</h2>
    <p class="text-sm text-muted">
      Dữ liệu tham khảo; địa chỉ chính thức theo cơ quan có thẩm quyền. Không tự động thay đổi nơi cư trú hay đơn vị
      tiếp nhận hồ sơ.
    </p>
    <p v-if="data" class="text-xs text-muted">
      Nguồn:
      <a :href="data.source_url" target="_blank" rel="noopener noreferrer" class="underline">{{ data.source }}</a> ·
      {{ data.license }} · Bản dựng {{ data.built }} · Văn bản đến {{ data.law_date }}. Dữ liệu cũ: Thang Le Quoc (MIT).
    </p>
    <p v-if="error" role="alert" class="text-sm text-rose-700">{{ error }}</p>
    <button v-if="!data" type="button" class="btn-outline" :disabled="busy" @click="initialize">Tải danh mục</button>
    <fieldset v-else :disabled="busy" class="space-y-3">
      <legend class="font-semibold">Chế độ tra cứu</legend>
      <label class="block"><input v-model="mode" type="radio" value="current" /> Địa chỉ hiện hành</label>
      <label class="block"><input v-model="mode" type="radio" value="legacy" /> Đối chiếu địa chỉ cũ</label>
      <template v-if="mode === 'current'">
        <label class="block text-sm font-semibold"
          >Tỉnh / thành phố
          <select v-model="province" class="field mt-1">
            <option value="">Toàn quốc</option>
            <option v-for="p in provinces" :key="p.ma_tinh" :value="p.ma_tinh">
              {{ p.ten_day_du }} ({{ p.so_don_vi_cap_xa }})
            </option>
          </select>
        </label>
        <label class="block text-sm font-semibold"
          >Tên xã, mã xã hoặc mã bưu chính<input v-model="query" maxlength="120" type="search" class="field mt-1"
        /></label>
      </template>
      <template v-else>
        <p class="text-sm text-muted">
          Nhập mã xã cũ hoặc tên đầy đủ, ví dụ Phường Cống Vị. Không cần dấu; dùng thêm tên quận/huyện, tỉnh cũ để thu
          hẹp.
        </p>
        <label class="block text-sm font-semibold"
          >Mã xã cũ<input v-model="oldCode" maxlength="5" inputmode="numeric" class="field mt-1"
        /></label>
        <label class="block text-sm font-semibold"
          >Tên xã cũ<input v-model="oldName" maxlength="120" class="field mt-1"
        /></label>
        <label class="block text-sm font-semibold"
          >Quận / huyện cũ<input v-model="oldDistrict" maxlength="120" class="field mt-1"
        /></label>
        <label class="block text-sm font-semibold"
          >Tỉnh / thành phố cũ<input v-model="oldProvince" maxlength="120" class="field mt-1"
        /></label>
      </template>
      <button
        type="button"
        class="btn-outline"
        :disabled="mode === 'legacy' && !oldCode.trim() && !oldName.trim()"
        @click="search()"
      >
        Tra cứu
      </button>
    </fieldset>
    <p v-if="busy" role="status">Đang tải dữ liệu…</p>
    <div v-if="result" class="space-y-3" aria-live="polite">
      <p class="font-semibold">{{ result.total ?? result.candidate_count }} kết quả. {{ statusText }}</p>
      <p v-if="result.truncated" class="text-sm">Có quá nhiều kết quả; nhập thêm địa phương cũ để thu hẹp.</p>
      <article
        v-for="w in result.items"
        :key="w.ma_xa"
        :class="[
          'rounded-lg border p-3',
          selected?.ma_xa === w.ma_xa ? 'border-brand-500 bg-brand-50 ring-2 ring-brand-200' : '',
        ]"
      >
        <p class="font-bold">{{ w.ten }}, {{ w.ten_tinh }}</p>
        <p class="text-sm">Mã hành chính: {{ w.ma_xa }} · Bưu chính: {{ w.ma_buu_chinh }}</p>
        <p class="text-xs text-muted">{{ w.nghi_quyet }}</p>
        <ul v-if="w.evidence" class="list-disc pl-5 text-sm">
          <li v-for="(e, index) in w.evidence" :key="index">
            {{ e.ten_xa_cu }} · {{ e.quan_huyen_cu || 'Chưa rõ huyện' }} · {{ e.tinh_cu || 'Chưa rõ tỉnh' }} ·
            {{ e.pham_vi }}
          </li>
        </ul>
        <button type="button" class="btn-outline mt-2" :aria-pressed="selected?.ma_xa === w.ma_xa" @click="choose(w)">
          {{ selected?.ma_xa === w.ma_xa ? '✓ Đã chọn, xem khung soạn bên dưới' : 'Chọn để soạn địa chỉ' }}
        </button>
      </article>
      <div v-if="mode === 'current'" class="flex flex-wrap gap-2">
        <button type="button" class="btn-outline" :disabled="busy || offset === 0" @click="search(offset - 30)">
          Trang trước
        </button>
        <button
          type="button"
          class="btn-outline"
          :disabled="busy || offset + 30 >= (result.total || 0)"
          @click="search(offset + 30)"
        >
          Trang sau
        </button>
      </div>
    </div>
    <p
      v-if="notice"
      role="status"
      aria-live="polite"
      class="sticky bottom-2 z-10 rounded-lg border border-emerald-200 bg-emerald-50 px-3 py-2 text-sm font-semibold text-emerald-800 shadow-sm"
    >
      {{ notice }}
    </p>
    <div v-if="selected" ref="composer" class="space-y-3 rounded-lg border border-brand-300 bg-white p-4">
      <p class="font-bold">Soạn địa chỉ: {{ selected.ten }}, {{ selected.ten_tinh }}</p>
      <label class="block text-sm font-semibold"
        >Số nhà, đường, thôn / tổ dân phố (chỉ soạn trên thiết bị)<input
          ref="detailInput"
          v-model="detail"
          class="field mt-1"
          maxlength="200"
      /></label>
      <label class="block text-sm font-semibold"
        >Địa chỉ gợi ý (hãy kiểm tra trước khi sử dụng)<textarea
          :value="address"
          readonly
          class="field mt-1"
          rows="2"
        />
      </label>
      <p class="text-xs text-muted">
        Hệ thống không xác minh số nhà thuộc phần địa giới nào. Bạn có thể sao chép địa chỉ từ ô trên.
      </p>
      <div class="flex flex-wrap gap-2">
        <button type="button" class="btn-outline" @click="copyAddress">Sao chép địa chỉ</button>
        <button
          v-if="props.profile"
          type="button"
          class="btn-primary"
          :disabled="address.length > 250"
          @click="useAddress"
        >
          Thay địa chỉ đang soạn bằng địa chỉ này
        </button>
      </div>
    </div>
  </section>
</template>
