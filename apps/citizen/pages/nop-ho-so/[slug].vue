<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import {
  ArrowLeft,
  ArrowRight,
  CheckCircle2,
  AlertCircle,
  FileText,
  ShieldCheck,
  Save,
  Sparkles,
  BadgeCheck,
} from 'lucide-vue-next'
import type { Procedure, Application, CaseDocument } from '~/types/models'
import { getProcedureFormFields, validateProcedureForm, sanitizeProcedureForm } from '~/shared/procedure-forms'
import { phoneIssue } from '~/shared/identity-validation'

type Representation = {
  id: string
  represented_name: string
  procedure_id: string
  status: string
  valid_until: string
}
const route = useRoute()
const { data: auth } = await useFetch<{ authenticated: boolean; name?: string }>('/api/auth/me', {
  key: 'citizen-auth-filing',
})
const { data: representations } = await useFetch<{ items: Representation[] }>('/api/representations', {
  key: 'citizen-representations',
  default: () => ({ items: [] }),
})
const availableRepresentations = computed(() =>
  (representations.value?.items || []).filter(
    (r) => r.procedure_id === slug && r.status === 'verified' && r.valid_until >= new Date().toISOString().slice(0, 10),
  ),
)
const actingFor = ref<'self' | 'representative'>('self')
const representationId = ref('')
function chooseActingFor(mode: 'self' | 'representative') {
  actingFor.value = mode
  representationId.value = ''
  form.applicantName = mode === 'self' ? profile.value?.display_name || auth.value?.name || '' : ''
  confirmed.value = false
}
function chooseRepresentation(id: string) {
  representationId.value = id
  const selected = availableRepresentations.value.find((r) => r.id === id)
  form.applicantName = selected?.represented_name || ''
  confirmed.value = false
}
const slug = String(route.params.slug)
const initialDraftId = typeof route.query.draft === 'string' ? route.query.draft : ''
const batchId = typeof route.query.bundle === 'string' ? route.query.bundle : ''
const { data: batch } = await useFetch<{
  id: string
  shared_consent: boolean
  shared_data: { applicantName?: string; phone?: string }
  items: { procedure_id: string; application_id: string | null }[]
}>(`/api/service-batches/${encodeURIComponent(batchId || 'missing')}`, {
  key: `citizen-filing-batch:${batchId || 'none'}`,
  immediate: Boolean(batchId),
})
const {
  data: procedure,
  error: procedureError,
  refresh: retryProcedure,
} = await useFetch<Procedure>(`/api/procedures/${encodeURIComponent(slug)}`, { key: `citizen-procedure:${slug}` })
const { data: localities } = await useFetch<
  { id: string; code: string; name: string; canReceive: boolean; procedureOpen?: boolean }[]
>('/api/localities', { key: `citizen-localities:${slug}`, query: { procedureId: slug } })
// Không xã nào đang mở thủ tục này cho người dân (xã mình chưa mở và không có tuyến tiếp nhận khác): không cho khai.
const noReceiver = computed(
  () =>
    Boolean(procedure.value) &&
    !draftId.value &&
    Boolean(localities.value?.length) &&
    !localities.value!.some((l) => l.canReceive),
)
const { data: localitySuggestion } = await useFetch<{
  selectedTenantId: string
  suggestedTenantId: string
  suggestedTenantName: string
  basis: string
  canReceive: boolean
  notice: string
  approvalReference: string | null
  localityVerified: boolean
}>('/api/localities/recommendation', { key: `citizen-locality-recommendation:${slug}`, query: { procedureId: slug } })
const localityManuallyChosen = ref(false)
const selectedLocality = ref('')
const { data: profile } = await useFetch<{
  tenant_id: string
  display_name: string
  phone: string
  email: string
  address: string
}>('/api/profile', { key: 'citizen-profile' })
// Restore the draft during SSR, rather than rendering steps 2/3 before the data arrives.
const { data: existingDraft, error: draftLoadError } = await useAsyncData<Application | null>(
  `citizen-draft:${initialDraftId || 'new'}`,
  () =>
    initialDraftId
      ? useRequestFetch()<Application>(`/api/applications/${encodeURIComponent(initialDraftId)}`)
      : Promise.resolve(null),
  { default: () => null },
)
const isInvalidDraft = computed(
  () =>
    Boolean(initialDraftId) &&
    (Boolean(draftLoadError.value) ||
      existingDraft.value?.status !== 'draft' ||
      existingDraft.value?.procedure_id !== slug),
)
const parseStep = (value: unknown) => ([1, 2, 3].includes(Number(value)) ? Number(value) : 1)
// A copied URL must not bypass the document review step.
const allowReview = ref(false)
const step = ref(initialDraftId ? Math.min(parseStep(route.query.step), 2) : 1)
const draftId = ref(initialDraftId)
const busy = ref(false)
const errorText = ref('')
const confirmed = ref(false)
const versionNeedsReview = ref(Boolean(initialDraftId))
const form = reactive({ applicantName: '', phone: '', description: '' })
const formData = reactive<Record<string, string>>({})
const attempted = ref(false)
const today = new Date(Date.now() + 7 * 60 * 60 * 1000).toISOString().slice(0, 10)
const fields = computed(() => getProcedureFormFields(procedure.value?.id || slug))
const { data: guided } = await useFetch<{
  fields: { key: string; description: string; source: string | null }[]
  provenance?: string
  notice: string
}>(`/api/procedures/${encodeURIComponent(slug)}/guide`, { key: `procedure-form-guide:${slug}` })
const fieldGuide = (key: string) => guided.value?.fields.find((x) => x.key === key)
const guideQuestion = ref('')
const guideAnswer = ref('')
const guideOpen = ref(false)
function suggestNextField() {
  const field =
    fields.value.find((f) => f.required && !String(formData[f.key] || '').trim()) ||
    fields.value.find((f) => !String(formData[f.key] || '').trim())
  guideOpen.value = true
  guideAnswer.value = field
    ? `Bước tiếp theo: ${field.label}. ${fieldGuide(field.key)?.description || 'Nhập thông tin theo giấy tờ phù hợp.'}`
    : 'Bạn đã nhập các trường biểu mẫu hiện có. Hãy kiểm tra giấy tờ và chuyển đến bước rà soát.'
}
function askGuide() {
  const q = guideQuestion.value.trim().toLowerCase()
  if (q.length < 3) return
  const field = fields.value.find((f) => f.label.toLowerCase().includes(q) || q.includes(f.label.toLowerCase()))
  guideOpen.value = true
  guideAnswer.value = field
    ? `${field.label}: ${fieldGuide(field.key)?.description || 'Hãy đối chiếu giấy tờ phù hợp.'}`
    : 'Chưa xác định được trường cụ thể từ câu hỏi. Hãy chọn một trường hoặc hỏi cán bộ hỗ trợ; trợ lý không suy đoán yêu cầu pháp lý.'
}

type AutofillSuggestion = {
  fieldKey: string
  label: string
  key: string
  value: string
  source: 'self_declared' | 'oidc_verified'
  sourceLabel: string
  verifiedAt: string | null
}
const {
  data: autofill,
  error: autofillError,
  refresh: refreshAutofill,
} = await useFetch<{ suggestions: AutofillSuggestion[] }>('/api/citizen/autofill', {
  key: `citizen-autofill:${slug}`,
  query: { procedureId: slug },
  default: () => ({ suggestions: [] }),
})
const autofillSelected = ref<string[]>([])
const autofillApplied = ref<string[]>([])
const autofillReviewed = ref(true)
const selectedSuggestions = computed(() => autofill.value?.suggestions || [])
function applyAutofill() {
  if (actingFor.value !== 'self') return
  const applied: string[] = []
  for (const s of selectedSuggestions.value) {
    if (autofillSelected.value.includes(s.fieldKey)) {
      formData[s.fieldKey] = s.value
      applied.push(s.fieldKey)
    }
  }
  if (applied.length) {
    autofillApplied.value = [...new Set([...autofillApplied.value, ...applied])]
    autofillReviewed.value = false
    confirmed.value = false
  }
}
function autofillProvenance(fieldKey: string) {
  return selectedSuggestions.value.find((s) => s.fieldKey === fieldKey && formData[fieldKey] === s.value)
}

// Cross-device draft continuation. Form values are stored only after an initial, validated draft exists.
const cursorRevision = ref<number | null>(null)
const draftSyncMessage = ref('')
let autosaveTimer: ReturnType<typeof setTimeout> | null = null
let autosaveInProgress = false
async function loadDraftCursor() {
  if (!draftId.value) return
  try {
    const current = await $fetch<{ revision: number; step: number }>(
      `/api/citizen/draft-cursors/${encodeURIComponent(draftId.value)}`,
    )
    cursorRevision.value = current.revision
  } catch (error) {
    draftSyncMessage.value = 'Chưa thể kiểm tra trạng thái đồng bộ: ' + readableError(error)
  }
}
async function syncForm() {
  if (
    !draftId.value ||
    cursorRevision.value === null ||
    busy.value ||
    autosaveInProgress ||
    !autofillReviewed.value ||
    isInvalidDraft.value
  )
    return
  autosaveInProgress = true
  try {
    const result = await $fetch<{ revision: number; savedAt: string }>(
      `/api/applications/${encodeURIComponent(draftId.value)}/autosave`,
      {
        method: 'PUT',
        body: { formData: sanitizeProcedureForm(slug, formData), expectedRevision: cursorRevision.value },
      },
    )
    cursorRevision.value = result.revision
    draftSyncMessage.value = 'Đã đồng bộ bản nháp lúc ' + new Date(result.savedAt).toLocaleTimeString('vi-VN')
  } catch (error) {
    cursorRevision.value = null
    draftSyncMessage.value = 'Chưa thể tự lưu: ' + readableError(error) + ' Hãy làm mới trang để kiểm tra phiên bản.'
  } finally {
    autosaveInProgress = false
  }
}
watch(
  formData,
  () => {
    if (!draftId.value || cursorRevision.value === null || !autofillReviewed.value) return
    if (autosaveTimer) clearTimeout(autosaveTimer)
    autosaveTimer = setTimeout(() => {
      void syncForm()
    }, 1800)
  },
  { deep: true },
)
onMounted(() => {
  if (draftId.value) void loadDraftCursor()
})
onBeforeUnmount(() => {
  if (autosaveTimer) clearTimeout(autosaveTimer)
})
function applyPacket(fields: Record<string, string>) {
  if (actingFor.value !== 'self') return
  for (const [key, value] of Object.entries(fields))
    if (getProcedureFormFields(slug).some((f) => f.key === key)) formData[key] = value
  autofillApplied.value = [...new Set([...autofillApplied.value, ...Object.keys(fields)])]
  autofillReviewed.value = false
  confirmed.value = false
  draftSyncMessage.value = 'Gợi ý chưa lưu. Hãy rà soát, xác nhận dữ liệu tự điền và lưu bản nháp.'
}

const formIssues = computed(() => validateProcedureForm(procedure.value?.id || slug, formData))
const formError = (key: string) => formIssues.value.find((issue) => issue.key === key)?.message
const uploaded = ref<CaseDocument[]>([])
interface PreflightFinding {
  code: string
  message: string
  section: string
  target?: string
}
interface Preflight {
  ready: boolean
  blocking: PreflightFinding[]
  verify: PreflightFinding[]
  checkedAt: string
}
const {
  data: preflight,
  pending: checkingPreflight,
  refresh: refreshPreflight,
  error: preflightError,
} = await useFetch<Preflight>(() => `/api/applications/${encodeURIComponent(draftId.value || 'missing')}/preflight`, {
  key: `citizen-preflight:${initialDraftId || slug}`,
  immediate: false,
  watch: false,
})
// Đã xem phiên bản thủ tục mới: tải lại thủ tục và kết quả kiểm tra trước khi nộp.
function reloadAfterReview() {
  retryProcedure()
  refreshPreflight()
}

if (existingDraft.value?.status === 'draft' && existingDraft.value.procedure_id === slug) {
  const data = existingDraft.value
  if (data.representation_id) {
    actingFor.value = 'representative'
    representationId.value = data.representation_id
  }
  form.applicantName = data.applicant_name
  form.phone = data.applicant_phone || ''
  form.description = data.description || ''
  Object.assign(formData, sanitizeProcedureForm(slug, data.form_data || {}))
  uploaded.value = data.documents || []
  if (data.receiving_tenant_id) selectedLocality.value = data.receiving_tenant_id
}
watch(
  localitySuggestion,
  (value) => {
    if (value && !initialDraftId && !localityManuallyChosen.value) selectedLocality.value = value.selectedTenantId
  },
  { immediate: true },
)
watch(
  representations,
  () => {
    const requested = typeof route.query.representation === 'string' ? route.query.representation : ''
    if (!initialDraftId && requested && availableRepresentations.value.some((r) => r.id === requested)) {
      actingFor.value = 'representative'
      chooseRepresentation(requested)
    }
  },
  { immediate: true },
)
watch(
  profile,
  (value) => {
    if (value && !selectedLocality.value) selectedLocality.value = value.tenant_id || ''
    if (value && !form.applicantName && !initialDraftId && actingFor.value === 'self') {
      form.applicantName = value.display_name
      form.phone = value.phone || ''
    }
  },
  { immediate: true },
)
watch(
  () => route.query.step,
  (value) => {
    const requested = parseStep(value)
    step.value = draftId.value ? (requested === 3 && !allowReview.value ? 2 : requested) : 1
  },
)
// Explicit opt-in only: no sensitive field is copied from other component applications.
watch(
  batch,
  (value) => {
    if (
      !value?.shared_consent ||
      initialDraftId ||
      !value.items.some((i) => i.procedure_id === slug && !i.application_id)
    )
      return
    if (actingFor.value === 'self' && value.shared_data.applicantName && !form.applicantName)
      form.applicantName = value.shared_data.applicantName
    if (value.shared_data.phone && (!form.phone || form.phone === (profile.value?.phone || '')))
      form.phone = value.shared_data.phone
  },
  { immediate: true },
)
watch(
  form,
  () => {
    confirmed.value = false
  },
  { deep: true },
)
watch(
  formData,
  () => {
    confirmed.value = false
  },
  { deep: true },
)
watch(actingFor, () => {
  autofillSelected.value = []
  autofillApplied.value = []
  autofillReviewed.value = true
})
watch(
  uploaded,
  () => {
    confirmed.value = false
  },
  { deep: true },
)

const missing = computed(
  () =>
    procedure.value?.documents?.filter(
      (doc) => doc.is_required && !uploaded.value.some((upload) => upload.document_code === doc.document_code),
    ) || [],
)
const canNext = computed(
  () =>
    form.applicantName.trim().length >= 2 &&
    !phoneIssue(form.phone) &&
    formIssues.value.length === 0 &&
    (actingFor.value === 'self'
      ? form.applicantName.trim().normalize('NFC').toLocaleLowerCase('vi') ===
        (profile.value?.display_name || auth.value?.name || '').trim().normalize('NFC').toLocaleLowerCase('vi')
      : Boolean(availableRepresentations.value.find((r) => r.id === representationId.value))),
)

async function goStep(next: number) {
  if (next < 1 || next > 3 || busy.value || isInvalidDraft.value) return
  if (next > 1 && !draftId.value) return
  if (next === 3 && !canNext.value) return
  allowReview.value = next === 3
  confirmed.value = false
  errorText.value = ''
  step.value = next
  if (next === 3) await refreshPreflight()
  await navigateTo(
    {
      path: route.path,
      query: {
        step: String(next),
        ...(draftId.value ? { draft: draftId.value } : {}),
        ...(batchId ? { bundle: batchId } : {}),
      },
    },
    { replace: true },
  )
  if (draftId.value) {
    try {
      await $fetch(`/api/citizen/draft-cursors/${encodeURIComponent(draftId.value)}`, {
        method: 'PUT',
        body: { step: next },
      })
    } catch {
      draftSyncMessage.value = 'Không thể đồng bộ vị trí bước này.'
    }
  }
}
async function saveDraft() {
  attempted.value = true
  if (busy.value || !procedure.value || isInvalidDraft.value) return
  if (!selectedLocality.value || localities.value?.every((l) => l.id !== selectedLocality.value || !l.canReceive)) {
    errorText.value = 'Vui lòng chọn địa phương tiếp nhận được hỗ trợ'
    return
  }
  if (!canNext.value) {
    errorText.value = phoneIssue(form.phone) || formIssues.value[0]?.message || 'Kiểm tra họ tên người nộp hồ sơ'
    return
  }
  if (autofillApplied.value.length && !autofillReviewed.value) {
    errorText.value = 'Vui lòng rà soát và xác nhận dữ liệu đã tự điền trước khi lưu nháp'
    return
  }
  busy.value = true
  errorText.value = ''
  try {
    const payload = {
      ...(batchId && !draftId.value ? { batchId } : {}),
      procedureId: procedure.value.id,
      applicantName: form.applicantName.trim(),
      representationId: actingFor.value === 'representative' ? representationId.value : null,
      phone: form.phone.trim(),
      description: form.description.trim(),
      receivingTenantId: selectedLocality.value || undefined,
      formData: sanitizeProcedureForm(procedure.value.id, formData),
    }
    if (!draftId.value) {
      const response = await $fetch<{ id: string }>('/api/applications', { method: 'POST', body: payload })
      draftId.value = response.id
    } else {
      await $fetch(`/api/applications/${encodeURIComponent(draftId.value)}`, { method: 'PATCH', body: payload })
    }
    await loadDraftCursor()
    busy.value = false
    await refreshNuxtData('citizen-applications')
    await goStep(2)
  } catch (error) {
    errorText.value = readableError(error)
  } finally {
    busy.value = false
  }
}
function recordUpload(document: CaseDocument) {
  uploaded.value.unshift(document)
}
function removeUpload(id: string) {
  uploaded.value = uploaded.value.filter((document) => document.id !== id)
}
async function submit() {
  if (versionNeedsReview.value) {
    errorText.value = 'Hãy xác nhận đã rà soát phiên bản thủ tục mới trước khi nộp'
    return
  }
  if (busy.value || !draftId.value || isInvalidDraft.value || missing.value.length || !confirmed.value) return
  busy.value = true
  errorText.value = ''
  try {
    await refreshPreflight()
    if (!preflight.value?.ready)
      throw new Error(preflight.value?.blocking?.[0]?.message || 'Chưa kiểm tra xong tính đầy đủ của hồ sơ')
    await $fetch(`/api/applications/${encodeURIComponent(draftId.value)}/submit`, {
      method: 'POST',
      body: { confirmed: true },
    })
    await refreshNuxtData(['citizen-applications', 'citizen-notifications'])
    await navigateTo(`/nop-thanh-cong/${encodeURIComponent(draftId.value)}`)
  } catch (error) {
    errorText.value = readableError(error)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="citizen-subpage citizen-filing-page space-y-4">
    <CitizenFilingCompanion
      v-if="procedure && !isInvalidDraft"
      :procedure-id="slug"
      :application-id="draftId"
      :current-step="step"
      :acting-for="actingFor"
      @apply="applyPacket"
    />
    <p v-if="draftSyncMessage" class="rounded-lg bg-blue-50 p-2 text-xs text-brand-900" role="status">
      {{ draftSyncMessage }}
    </p>
    <NuxtLink
      v-if="batchId"
      :to="`/lien-thong/${batchId}`"
      class="inline-flex items-center gap-2 rounded-lg bg-blue-50 px-3 py-2 text-sm font-bold text-brand-700"
      >← Trở về nhóm hồ sơ</NuxtLink
    >
    <NuxtLink :to="`/thu-tuc/${slug}`" class="inline-flex items-center gap-1 text-xs font-semibold text-brand-700">
      <ArrowLeft :size="14" /> Chi tiết thủ tục
    </NuxtLink>

    <section v-if="procedureError" class="panel space-y-3 border-rose-200 p-6 text-rose-700" role="alert">
      <h2 class="font-bold">Không tải được thông tin thủ tục</h2>
      <p class="text-sm">Kiểm tra kết nối cơ sở dữ liệu rồi thử lại.</p>
      <button class="btn-outline" @click="retryProcedure()">Thử lại</button>
    </section>
    <section v-else-if="isInvalidDraft" class="panel space-y-3 border-amber-200 p-6" role="alert">
      <h2 class="font-bold text-amber-800">Không thể tiếp tục bản nháp này</h2>
      <p class="text-sm text-slate-600">
        Bản nháp không tồn tại, đã nộp, không thuộc tài khoản hoặc không đúng thủ tục.
      </p>
      <NuxtLink to="/ho-so" class="btn-outline">Quay về hồ sơ của tôi</NuxtLink>
    </section>
    <section v-else-if="noReceiver" class="panel space-y-3 border-amber-200 p-6" role="alert">
      <h2 class="font-bold text-amber-800">Xã của bạn chưa mở thủ tục này trên cổng trực tuyến</h2>
      <p class="text-sm text-slate-600">
        Thủ tục "{{ procedure?.title }}" hiện chưa nhận hồ sơ trực tuyến ở xã của bạn. Vui lòng chọn thủ tục khác hoặc
        liên hệ UBND xã để được hướng dẫn.
      </p>
      <div class="flex flex-wrap gap-2">
        <NuxtLink to="/thu-tuc" class="btn-primary">Xem thủ tục khác</NuxtLink>
        <NuxtLink to="/lien-he" class="btn-outline">Liên hệ hỗ trợ</NuxtLink>
      </div>
    </section>
    <template v-else-if="procedure">
      <DraftProcedureAlert
        v-if="draftId"
        :draft-id="draftId"
        @status="versionNeedsReview = $event"
        @reviewed="reloadAfterReview"
      />
      <div class="panel p-4">
        <div class="mb-3 flex flex-wrap items-center justify-between gap-3">
          <div>
            <p class="text-xs font-bold text-brand-600">THỦ TỤC TRỰC TUYẾN</p>
            <h2 class="text-xl font-black">{{ procedure.title }}</h2>
          </div>
          <span
            v-if="draftId"
            class="max-w-full break-all rounded-lg bg-blue-50 px-3 py-2 text-xs font-bold text-blue-700"
          >
            Bản nháp: {{ draftId }}
          </span>
        </div>
        <div class="grid grid-cols-1 gap-2 min-[440px]:grid-cols-3" aria-label="Các bước nộp hồ sơ">
          <div
            v-for="(title, index) in ['Điền biểu mẫu', 'Tải giấy tờ', 'Xác nhận & nộp']"
            :key="title"
            :class="[
              'rounded-lg px-2 py-3 text-center text-xs font-bold sm:text-sm',
              step === index + 1
                ? 'bg-brand-600 text-white'
                : step > index + 1
                  ? 'bg-green-100 text-green-800'
                  : 'bg-slate-100 text-slate-500',
            ]"
            :aria-current="step === index + 1 ? 'step' : undefined"
          >
            {{ index + 1 }}. {{ title }}
          </div>
        </div>
      </div>

      <form v-if="step === 1" class="panel space-y-5 p-4 sm:p-5" @submit.prevent="saveDraft">
        <section
          class="space-y-3 rounded-xl border border-blue-200 bg-blue-50/60 p-3"
          aria-label="Trợ lý hướng dẫn kê khai"
        >
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h3 class="text-sm font-extrabold text-brand-900">Trợ lý hướng dẫn kê khai từng bước</h3>
            <button type="button" class="btn-outline !text-xs" @click="suggestNextField">Gợi ý bước tiếp theo</button>
          </div>
          <div class="flex flex-wrap gap-2">
            <input
              v-model="guideQuestion"
              class="field min-w-0 flex-1"
              minlength="3"
              maxlength="120"
              placeholder="Bạn chưa hiểu trường nào?"
            /><button type="button" class="btn-outline" @click="askGuide">Giải thích</button>
          </div>
          <p v-if="guideOpen" class="rounded-lg bg-white p-3 text-sm" role="status">{{ guideAnswer }}</p>
          <p class="text-xs text-muted">
            Hướng dẫn từ biểu mẫu và nguồn đang công bố; không tự sửa hoặc nộp thay công dân. {{ guided?.notice }}
          </p>
        </section>

        <h3 class="section-label">Thông tin người nộp hồ sơ</h3>
        <fieldset class="rounded-xl border border-slate-200 p-3">
          <legend class="px-1 text-sm font-extrabold text-brand-900">Bạn thực hiện thủ tục cho ai?</legend>
          <div class="flex flex-wrap gap-4 text-sm">
            <label class="inline-flex items-center gap-2"
              ><input
                type="radio"
                name="representative-mode"
                :checked="actingFor === 'self'"
                @change="chooseActingFor('self')"
              />Cho bản thân</label
            ><label class="inline-flex items-center gap-2"
              ><input
                type="radio"
                name="representative-mode"
                :checked="actingFor === 'representative'"
                @change="chooseActingFor('representative')"
              />Đại diện người thân</label
            >
          </div>
          <div v-if="actingFor === 'representative'" class="mt-3 space-y-2">
            <label class="field-label" for="filing-representation">Quyền đại diện đã được xác minh *</label
            ><select
              id="filing-representation"
              class="field"
              :value="representationId"
              required
              @change="chooseRepresentation(($event.target as HTMLSelectElement).value)"
            >
              <option value="">Chọn người được đại diện</option>
              <option v-for="item in availableRepresentations" :key="item.id" :value="item.id">
                {{ item.represented_name }} (hạn {{ item.valid_until }})
              </option>
            </select>
            <p class="text-xs text-amber-800">
              Chỉ hiện quyền đã được xác minh, còn hạn và đúng thủ tục.
              <NuxtLink to="/dai-dien" class="font-bold underline">Đăng ký/kiểm tra quyền đại diện</NuxtLink>
            </p>
          </div>
          <p v-else class="mt-2 text-xs text-muted">
            Tên người kê khai phải khớp tài khoản đăng nhập. Nếu làm thay người khác, hãy chọn Đại diện người thân.
          </p>
        </fieldset>
        <div class="rounded-xl border border-blue-200 bg-blue-50 p-3">
          <label for="receiving-locality" class="field-label">Địa phương tiếp nhận hồ sơ</label>
          <select
            id="receiving-locality"
            v-model="selectedLocality"
            class="field"
            required
            aria-describedby="locality-hint"
            @change="localityManuallyChosen = true"
          >
            <option value="">Chọn địa phương</option>
            <option v-for="loc in localities || []" :key="loc.id" :value="loc.id" :disabled="!loc.canReceive">
              {{ loc.name
              }}{{
                loc.canReceive
                  ? ''
                  : loc.procedureOpen === false
                    ? ' (xã chưa mở thủ tục này)'
                    : ' (chưa có tuyến tiếp nhận được duyệt)'
              }}
            </option>
          </select>
          <p v-if="localitySuggestion" class="mt-2 text-xs font-semibold text-brand-700">
            Gợi ý: {{ localitySuggestion.suggestedTenantName }} · {{ localitySuggestion.basis }}
          </p>
          <p v-if="localitySuggestion?.approvalReference" class="mt-2 text-xs text-muted">
            Tuyến tiếp nhận được duyệt: {{ localitySuggestion.approvalReference }}
          </p>
          <p v-if="localitySuggestion && !localitySuggestion.localityVerified" class="mt-2 text-xs text-amber-900">
            Địa phương cư trú chưa được xác minh qua nguồn định danh đáng tin cậy; cơ quan tiếp nhận có thể cần đối
            chiếu thêm.
          </p>
          <p id="locality-hint" class="mt-2 text-xs text-blue-800">
            {{
              localitySuggestion?.notice || 'Chỉ được gửi hồ sơ đến địa phương đã được hệ thống cấp quyền tiếp nhận.'
            }}
          </p>
          <NuxtLink to="/ho-so-ca-nhan" class="mt-1 inline-block text-xs font-bold text-brand-700 underline"
            >Cập nhật địa phương tự khai trong hồ sơ cá nhân</NuxtLink
          >
        </div>
        <div class="grid gap-4 sm:grid-cols-2">
          <div>
            <label for="applicant-name" class="field-label">Họ và tên <span class="text-rose-500">*</span></label>
            <input
              id="applicant-name"
              v-model="form.applicantName"
              class="field"
              required
              minlength="2"
              maxlength="100"
              autocomplete="name"
              readonly
              :aria-readonly="true"
            />
          </div>
          <div>
            <label for="applicant-phone" class="field-label">Số điện thoại</label>
            <input
              id="applicant-phone"
              v-model="form.phone"
              class="field"
              type="tel"
              maxlength="20"
              inputmode="tel"
              autocomplete="tel"
              :aria-invalid="attempted && Boolean(phoneIssue(form.phone))"
              aria-describedby="phone-issue"
            />
            <p
              id="phone-issue"
              v-if="attempted && phoneIssue(form.phone)"
              role="alert"
              class="mt-1 text-xs text-rose-700"
            >
              {{ phoneIssue(form.phone) }}
            </p>
          </div>
          <div class="sm:col-span-2">
            <label for="applicant-note" class="field-label">Ghi chú</label>
            <textarea
              id="applicant-note"
              v-model="form.description"
              class="field"
              rows="2"
              maxlength="500"
              placeholder="Ghi chú thêm (nếu có)"
            />
          </div>
        </div>
        <div class="space-y-3 border-t border-slate-100 pt-4">
          <div>
            <h3 class="section-label !mb-1">Thông tin riêng của thủ tục</h3>
            <p class="text-xs text-muted">
              Biểu mẫu hướng dẫn thử nghiệm theo từng thủ tục; vui lòng đối chiếu biểu mẫu chính thức khi thực hiện thực
              tế.
            </p>
          </div>
          <div
            v-if="actingFor === 'self'"
            class="space-y-3 rounded-xl border border-blue-200 bg-blue-50/60 p-4"
            role="region"
            aria-label="Trợ lý tự điền biểu mẫu"
          >
            <div class="flex items-center gap-2">
              <Sparkles class="text-brand-600" :size="19" />
              <h4 class="font-extrabold text-brand-900">Gợi ý điền từ hồ sơ cá nhân</h4>
            </div>
            <p class="text-xs leading-5 text-slate-600">
              Dữ liệu chỉ được điền khi bạn tự chọn và bấm áp dụng; trường thuộc về người thân hoặc người khác sẽ không
              được tự điền.
            </p>
            <p v-if="autofillError" role="alert" class="text-xs text-rose-700">
              Không tải được dữ liệu tự điền.
              <button type="button" class="font-bold underline" @click="refreshAutofill()">Thử lại</button>
            </p>
            <p v-else-if="!selectedSuggestions.length" class="text-xs text-slate-600">
              Chưa có trường phù hợp hoặc dữ liệu cần thiết.
              <NuxtLink to="/ho-so-ca-nhan" class="font-bold text-brand-700 underline">Cập nhật hồ sơ cá nhân</NuxtLink
              >.
            </p>
            <div v-else class="grid gap-2">
              <label
                v-for="s in selectedSuggestions"
                :key="s.fieldKey"
                class="flex items-start gap-3 rounded-lg border border-slate-200 bg-white p-3 text-xs"
                ><input
                  v-model="autofillSelected"
                  :value="s.fieldKey"
                  type="checkbox"
                  class="mt-0.5 accent-blue-700"
                /><span class="min-w-0 flex-1"
                  ><b class="block text-sm">{{ s.label }}</b
                  ><span class="mt-1 block break-words">{{
                    s.key === 'citizenIdentifier' ? '••••••••' + s.value.slice(-4) : s.value
                  }}</span
                  ><span :class="['mt-1 block', s.source === 'oidc_verified' ? 'text-green-700' : 'text-amber-800']"
                    >{{
                      s.source === 'oidc_verified' ? 'Đã xác minh qua nguồn định danh' : 'Dữ liệu công dân tự khai'
                    }}
                    · {{ s.sourceLabel }}</span
                  ><span v-if="formData[s.fieldKey]" class="mt-1 block text-slate-500"
                    >Đã có giá trị trong biểu mẫu. Áp dụng sẽ thay thế giá trị hiện tại.</span
                  ></span
                ></label
              >
            </div>
            <button
              v-if="selectedSuggestions.length"
              type="button"
              class="btn-outline !text-xs"
              :disabled="!autofillSelected.length"
              @click="applyAutofill"
            >
              <Sparkles :size="15" />Áp dụng {{ autofillSelected.length }} trường đã chọn
            </button>
            <label
              v-if="autofillApplied.length"
              class="flex items-start gap-2 rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs leading-5 text-amber-900"
              ><input v-model="autofillReviewed" type="checkbox" class="mt-0.5 accent-blue-700" /><span
                >Tôi đã kiểm tra lại từng giá trị vừa tự điền và nguồn dữ liệu của chúng trước khi lưu hồ sơ.</span
              ></label
            >
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <div v-for="field in fields" :key="field.key" :class="field.type === 'textarea' ? 'sm:col-span-2' : ''">
              <label :for="`citizen-field-${field.key}`" class="field-label"
                >{{ field.label }} <span v-if="field.required" class="text-rose-500" aria-hidden="true">*</span></label
              >
              <p v-if="fieldGuide(field.key)" class="mb-2 text-xs text-brand-700">
                Hướng dẫn từng bước: {{ fieldGuide(field.key)?.description }}
                <a
                  v-if="fieldGuide(field.key)?.source"
                  :href="fieldGuide(field.key)?.source || undefined"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="underline"
                  >Nguồn công bố</a
                >
              </p>
              <select
                v-if="field.type === 'select'"
                :id="`citizen-field-${field.key}`"
                v-model="formData[field.key]"
                class="field"
                :required="field.required"
                :aria-invalid="attempted && Boolean(formError(field.key))"
              >
                <option value="">-- Chọn thông tin --</option>
                <option v-for="option in field.options" :key="option" :value="option">{{ option }}</option>
              </select>
              <textarea
                v-else-if="field.type === 'textarea'"
                :id="`citizen-field-${field.key}`"
                v-model="formData[field.key]"
                class="field"
                rows="3"
                :maxlength="field.maxLength || 500"
                :required="field.required"
                :placeholder="field.placeholder || ''"
                :aria-invalid="attempted && Boolean(formError(field.key))"
              />
              <input
                v-else
                :id="`citizen-field-${field.key}`"
                v-model="formData[field.key]"
                class="field"
                :type="field.type === 'number' || field.type === 'citizenId' ? 'text' : field.type"
                :inputmode="field.type === 'number' || field.type === 'citizenId' ? 'numeric' : undefined"
                :required="field.required"
                :maxlength="field.maxLength || undefined"
                :minlength="field.minLength || undefined"
                :pattern="field.type === 'number' ? '[0-9]*' : undefined"
                :max="field.type === 'date' ? today : undefined"
                :aria-describedby="field.help || (attempted && formError(field.key)) ? `hint-${field.key}` : undefined"
                :placeholder="field.placeholder || ''"
                :aria-invalid="attempted && Boolean(formError(field.key))"
              />
              <p
                v-if="autofillApplied.includes(field.key) && autofillProvenance(field.key)"
                :class="[
                  'mt-1 flex items-center gap-1 text-xs',
                  autofillProvenance(field.key)?.source === 'oidc_verified' ? 'text-green-700' : 'text-amber-700',
                ]"
              >
                <BadgeCheck :size="13" />Đã áp dụng từ: {{ autofillProvenance(field.key)?.sourceLabel }} — hãy kiểm tra
                giá trị.
              </p>
              <p v-if="field.help" :id="`hint-${field.key}`" class="mt-1 text-xs text-muted">{{ field.help }}</p>
              <p
                v-if="attempted && formError(field.key)"
                :id="`hint-${field.key}`"
                class="mt-1 text-xs font-medium text-rose-700"
                role="alert"
              >
                {{ formError(field.key) }}
              </p>
            </div>
          </div>
        </div>
        <div class="flex flex-col items-stretch gap-3 border-t pt-4 sm:flex-row sm:items-center sm:justify-between">
          <span class="text-xs text-muted">Các ô * là bắt buộc · Lưu nháp trước khi tải giấy tờ</span>
          <button type="submit" class="btn-primary w-full sm:w-auto" :disabled="busy">
            <Save :size="16" /> {{ busy ? 'Đang lưu...' : 'Lưu nháp và tiếp tục' }} <ArrowRight :size="16" />
          </button>
        </div>
      </form>

      <section v-else-if="step === 2" class="panel space-y-4 p-4 sm:p-5">
        <div>
          <h3 class="section-label"><FileText class="text-brand-600" :size="21" />Thành phần giấy tờ</h3>
          <p class="text-sm text-muted">
            Tải các giấy tờ bắt buộc; bạn có thể sang bước rà soát để xem mục còn thiếu, nhưng chưa thể gửi hồ sơ khi
            còn lỗi.
          </p>
        </div>
        <DocUploader
          :application-id="draftId"
          :requirements="procedure.documents || []"
          :uploaded="uploaded"
          @uploaded="recordUpload"
          @deleted="removeUpload"
        />
        <div
          :class="[
            'rounded-lg p-3 text-sm font-semibold',
            missing.length ? 'bg-amber-50 text-amber-800' : 'bg-green-50 text-green-800',
          ]"
          role="status"
        >
          <AlertCircle v-if="missing.length" :size="16" class="mr-1 inline" />
          <CheckCircle2 v-else :size="16" class="mr-1 inline" />
          {{
            missing.length
              ? `Còn thiếu ${missing.length} giấy tờ bắt buộc: ${missing.map((d) => d.document_name).join(', ')}`
              : 'Đã đủ các loại giấy tờ bắt buộc.'
          }}
        </div>
        <div class="flex flex-col gap-2 border-t pt-4 sm:flex-row sm:justify-between">
          <button type="button" class="btn-outline w-full sm:w-auto" @click="goStep(1)">
            <ArrowLeft :size="15" /> Quay lại
          </button>
          <button type="button" class="btn-primary w-full sm:w-auto" @click="goStep(3)">
            Tiếp tục rà soát <ArrowRight :size="15" />
          </button>
        </div>
      </section>

      <section v-else class="panel space-y-4 p-4 sm:p-5">
        <h3 class="section-label"><ShieldCheck class="text-brand-600" :size="21" />Rà soát và xác nhận</h3>
        <div class="grid gap-3 sm:grid-cols-2">
          <p class="rounded-lg bg-brand-50 p-3 text-sm"><b class="block">Thủ tục</b>{{ procedure.title }}</p>
          <p class="rounded-lg bg-brand-50 p-3 text-sm">
            <b class="block">{{ actingFor === 'representative' ? 'Người được đại diện' : 'Người làm thủ tục' }}</b
            >{{ form.applicantName }}
          </p>
          <p v-if="actingFor === 'representative'" class="rounded-lg bg-brand-50 p-3 text-sm">
            <b class="block">Người thực hiện</b>{{ auth?.name || profile?.display_name }}
          </p>
          <p class="break-all rounded-lg bg-brand-50 p-3 text-sm"><b class="block">Mã bản nháp</b>{{ draftId }}</p>
          <p class="rounded-lg bg-brand-50 p-3 text-sm">
            <b class="block">Giấy tờ</b>{{ uploaded.length }} tệp đã tải lên
          </p>
        </div>
        <div class="rounded-xl border border-slate-200 p-4">
          <h4 class="mb-3 text-sm font-extrabold">Thông tin đã kê khai</h4>
          <dl class="grid gap-x-4 gap-y-3 text-sm sm:grid-cols-2">
            <div v-for="field in fields" :key="field.key" class="min-w-0">
              <dt class="text-xs font-semibold text-slate-500">{{ field.label }}</dt>
              <dd class="break-words font-semibold">{{ formData[field.key] || 'Không cung cấp' }}</dd>
              <dd
                v-if="autofillApplied.includes(field.key) && autofillProvenance(field.key)"
                class="mt-1 text-xs text-brand-700"
              >
                Nguồn tự điền: {{ autofillProvenance(field.key)?.sourceLabel }}
              </dd>
            </div>
          </dl>
        </div>
        <p
          :class="[
            'rounded-lg border p-3 text-sm',
            missing.length
              ? 'border-amber-200 bg-amber-50 text-amber-800'
              : 'border-green-200 bg-green-50 text-green-900',
          ]"
        >
          {{
            missing.length
              ? 'Hồ sơ chưa đủ giấy tờ bắt buộc. Hãy quay lại bước tải giấy tờ.'
              : `Đã đủ ${procedure.documents?.filter((d) => d.is_required).length || 0} loại giấy tờ bắt buộc (mô phỏng).`
          }}
        </p>
        <div
          class="rounded-xl border border-blue-200 bg-blue-50/40 p-4"
          role="region"
          aria-labelledby="preflight-title"
        >
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h4 id="preflight-title" class="font-extrabold text-brand-900">Kiểm tra hồ sơ trước khi nộp</h4>
            <button
              type="button"
              class="btn-outline !px-3 !py-1.5 !text-xs"
              :disabled="checkingPreflight"
              @click="refreshPreflight()"
            >
              {{ checkingPreflight ? 'Đang kiểm tra...' : 'Kiểm tra lại' }}
            </button>
          </div>
          <p class="mt-2 text-xs text-muted">
            Kết quả đối chiếu trên dữ liệu bản nháp đã lưu. Không thay thế việc thẩm định của cơ quan có thẩm quyền.
          </p>
          <p v-if="preflightError" role="alert" class="mt-3 text-sm text-rose-700">
            Không thể kiểm tra hồ sơ. Hãy thử lại trước khi nộp.
          </p>
          <p
            v-else-if="preflight?.ready"
            class="mt-3 rounded-lg bg-green-50 p-3 text-sm font-bold text-green-800"
            role="status"
          >
            Các điều kiện kiểm tra tự động đã đạt.
          </p>
          <div v-if="preflight?.blocking?.length" class="mt-3 space-y-2" role="alert">
            <p class="font-bold text-rose-800">Cần hoàn thiện {{ preflight.blocking.length }} mục:</p>
            <p
              v-for="issue in preflight.blocking"
              :key="issue.section + issue.code"
              class="rounded-lg bg-rose-50 p-2 text-sm text-rose-800"
            >
              • {{ issue.message }}
            </p>
          </div>
          <div v-if="preflight?.verify?.length" class="mt-3 space-y-1">
            <p class="text-sm font-bold text-amber-900">Nội dung cần cán bộ xác minh</p>
            <p v-for="issue in preflight.verify" :key="issue.code" class="text-xs text-amber-900">
              • {{ issue.message }}
            </p>
          </div>
        </div>
        <label class="flex cursor-pointer items-start gap-3 rounded-lg border p-3 text-sm">
          <input v-model="confirmed" type="checkbox" class="mt-1 h-4 w-4 accent-brand-600" />
          <span
            >Tôi xác nhận thông tin đã kê khai và giấy tờ đã đính kèm là chính xác; nếu nộp thay người thân, quyền đại
            diện đã được kiểm tra; hiểu đây là hệ thống thử nghiệm với dữ liệu giả.</span
          >
        </label>
        <div class="flex flex-col gap-2 border-t pt-4 sm:flex-row sm:justify-between">
          <button type="button" class="btn-outline w-full sm:w-auto" @click="goStep(2)">
            <ArrowLeft :size="15" /> Quay lại
          </button>
          <button
            type="button"
            class="btn-primary w-full sm:w-auto"
            :disabled="
              versionNeedsReview ||
              !confirmed ||
              Boolean(missing.length) ||
              !preflight?.ready ||
              Boolean(preflightError) ||
              checkingPreflight ||
              busy
            "
            @click="submit"
          >
            {{ busy ? 'Đang gửi...' : 'Xác nhận & nộp hồ sơ' }} <CheckCircle2 :size="16" />
          </button>
        </div>
      </section>
      <p v-if="errorText" role="alert" class="rounded-lg border border-rose-200 bg-rose-50 p-3 text-sm text-rose-700">
        {{ errorText }}
      </p>
      <p class="text-xs text-muted">
        Thời hạn, thành phần và nghiệp vụ là minh họa; chưa kết nối Flowable, OCR hoặc chữ ký số thật.
      </p>
    </template>
  </div>
</template>
