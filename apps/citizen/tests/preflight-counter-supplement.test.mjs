// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const root = new URL('../../../', import.meta.url)
const read = (path) => readFileSync(new URL(path, root), 'utf8')
const caseApi = read('modules/xa/db/28-citizen-api-case.sql')
const fn = (name) => caseApi.slice(caseApi.indexOf(`FUNCTION api.${name}(`)).split('END $$;')[0]
const core = read('modules/xa/db/21-citizen-api-core-flow.sql')
test('Preflight verifies persisted form and required document types at API and submission', () => {
  const checker = read('apps/citizen/server/utils/preflight.ts')
  assert.match(checker, /validateProcedureForm/)
  assert.match(checker, /citizenRpc<DraftFacts>\(event,'citizen_draft_preflight'/)
  assert.match(fn('citizen_draft_preflight'), /procedure_documents d[\s\S]*d\.is_required/)
  assert.match(fn('citizen_draft_preflight'), /public\.citizen_check_applicant\(r\.representation_id/)
  assert.match(fn('citizen_draft_preflight'), /public\.citizen_receiver_permitted\(/)
  assert.match(checker, /Cần cán bộ kiểm tra/)
  const submit = read('apps/citizen/server/api/applications/[id]/submit.post.ts')
  assert.match(submit, /validateProcedureForm/)
  assert.match(core, /FROM procedure_documents d\s*WHERE d\.procedure_id = r\.procedure_id AND d\.is_required/)
  const form = read('apps/citizen/pages/nop-ho-so/[slug].vue')
  assert.match(form, /preflight\?\.blocking/)
  assert.match(form, /preflight\?\.verify/)
  assert.match(form, /!preflight\?\.ready/)
})
test('Counter queue allocates tickets atomically and limits cross-tenant access', () => {
  const sql = read('modules/xa/db/12-citizen-case-review-counter.sql')
  assert.match(sql, /citizen_book_counter_slot/)
  assert.match(sql, /FOR UPDATE/)
  assert.match(sql, /next_ticket_no=next_ticket_no\+1/)
  assert.match(sql, /s\.tenant_id<>v_tenant/)
  assert.match(sql, /status IN \('booked','checked_in','serving'\)/)
  assert.match(sql, /published AND starts_at>now\(\)/)
  assert.match(sql, /REVOKE ALL ON FUNCTION api\.set_counter_ticket_status/)
  assert.match(sql, /GRANT EXECUTE ON FUNCTION citizen_cancel_counter_booking/)
  assert.match(read('apps/citizen/server/api/counter/bookings/index.post.ts'), /'citizen_counter_book'/)
  assert.match(
    read('modules/xa/db/30-citizen-api-appointment.sql'),
    /RETURN public\.citizen_book_counter_slot\(p_slot_id\)/,
  )
  assert.match(read('apps/citizen/pages/lich-hen-mot-cua.vue'), /Đang phục vụ/)
})
test('Citizen-facing stages are derived from authenticated staff updates, not invented workflow deadlines', () => {
  assert.match(read('apps/citizen/server/api/applications/[id]/stages.get.ts'), /'citizen_case_stages'/)
  assert.match(fn('citizen_case_stages'), /FROM citizen_case_stage_updates/)
  const ui = read('apps/citizen/components/CaseTimeline.vue')
  assert.match(ui, /Chỉ hiển thị công đoạn do cán bộ cập nhật/)
  assert.match(ui, /Chưa có thông tin công đoạn chi tiết/)
  assert.match(ui, /stage\.reason/)
})
test('Structured supplement demands specific fresh documents or field responses', () => {
  const sql = read('modules/xa/db/12-citizen-case-review-counter.sql')
  assert.match(sql, /api\.request_citizen_case_supplement/)
  assert.match(sql, /citizen_answer_supplement_item/)
  assert.match(sql, /d\.uploaded_at>r\.created_at/)
  assert.match(sql, /a\.form_data \? \(item->>'key'\)/)
  assert.match(
    read('apps/citizen/server/api/applications/[id]/complete-supplement.post.ts'),
    /'citizen_complete_supplement'/,
  )
  const complete = fn('citizen_complete_supplement')
  assert.match(complete, /v_requested = 0 AND v_new = 0/)
  assert.match(complete, /r\.kind = 'field'/)
  assert.match(complete, /r\.kind = 'document'[\s\S]*uploaded_at > r\.created_at/)
  const ui = read('apps/citizen/pages/ho-so/[id]/bo-sung.vue')
  assert.match(ui, /Cán bộ chưa gửi danh sách chi tiết/)
  assert.match(ui, /eligibleDocs\(item\)/)
})
