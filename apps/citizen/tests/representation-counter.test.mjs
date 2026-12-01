// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8')
const core = read('../../../modules/xa/db/21-citizen-api-core-flow.sql')
const sql = read('../../../modules/xa/db/05-citizen-representation-counter.sql')
const compose = read('../../../modules/xa/module.json')
const create = read('../server/api/applications/index.post.ts')
const update = read('../server/api/applications/[id].patch.ts')
const submit = read('../server/api/applications/[id]/submit.post.ts')
const helper = read('../server/utils/representations.ts')
const repApi = read('../../../modules/xa/db/29-citizen-api-representation.sql')
const repFn = (name) => repApi.slice(repApi.indexOf(`FUNCTION api.${name}(`)).split('END $$;')[0]
const counter = read('../pages/tai-quay.vue')
const counterAPI = read('../server/api/counter/sessions/index.post.ts')
const counterGet = read('../server/api/counter/sessions/current.get.ts')
const session = read('../server/utils/counter-sessions.ts')

test('Representation tables have owner-tenant RLS, append-only audit and separate verification authority', () => {
  assert.match(sql, /CREATE TABLE IF NOT EXISTS citizen_representations/)
  assert.match(sql, /CREATE TABLE IF NOT EXISTS citizen_representation_audit/)
  assert.match(sql, /citizen_representations FORCE ROW LEVEL SECURITY/)
  assert.match(sql, /citizen_representation_audit FORCE ROW LEVEL SECURITY/)
  assert.match(sql, /app\.citizen_id/)
  assert.match(sql, /app\.tenant_id/)
  assert.match(sql, /WITH CHECK \(citizen_id/)
  assert.match(sql, /verified_by IS NOT NULL AND verified_at IS NOT NULL AND evidence_key IS NOT NULL/)
  assert.match(sql, /GRANT UPDATE \(evidence_key, evidence_name, evidence_type, updated_at\)/)
  assert.doesNotMatch(sql, /GRANT UPDATE \(status/)
  assert.match(sql, /citizen_revoke_own_representation/)
  assert.match(sql, /audit_representation_status/)
  assert.match(compose, /05-citizen-representation-counter\.sql/)
})

test('Application draft, edit and submit validate approved scoped authority with final recheck', () => {
  for (const f of [create, update]) assert.match(f, /representationId/)
  // Tạo, sửa bản nháp và nộp hồ sơ đều kiểm tra lại quyền đại diện trong lõi.
  assert.match(core, /citizen_check_applicant\(p_representation_id, p_procedure_id, p_applicant_name\)/)
  assert.match(core, /citizen_check_applicant\(r\.representation_id, r\.procedure_id, r\.applicant_name\)/)
  assert.match(core, /status = 'verified' AND evidence_key IS NOT NULL\s*AND valid_until >= CURRENT_DATE/)
  assert.match(core, /WHERE id = p_representation AND procedure_id = p_procedure AND status = 'verified'/)
  assert.match(core, /citizen_same_name\(v_name, p_name\)/)
  assert.match(helper, /representedName/)
  assert.match(core, /'application_submitted'/)
  assert.match(core, /'application_created'/)
  assert.match(read('../pages/nop-ho-so/[slug].vue'), /Đại diện người thân/)
})

test('Citizen may only request, upload and revoke; evidence is owner-scoped and format checked', () => {
  assert.match(read('../server/api/representations/index.post.ts'), /citizenRpc\(event,'citizen_representation_create'/)
  assert.match(read('../server/api/representations/index.post.ts'), /statusMessage/)
  assert.match(
    repFn('citizen_representation_evidence_set'),
    /WHERE id = p_representation_id AND status = 'pending' FOR UPDATE/,
  )
  assert.match(read('../server/api/representations/[id]/evidence.post.ts'), /5\*1024\*1024/)
  assert.match(
    read('../server/api/representations/[id]/evidence.get.ts'),
    /citizenRpc<[^>]+>\(event,'citizen_representation_evidence'/,
  )
  assert.match(repFn('citizen_representation_revoke'), /citizen_revoke_own_representation/)
  assert.match(read('../pages/dai-dien.vue'), /Chờ xác minh/)
  assert.match(read('../pages/dai-dien.vue'), /Lịch sử/)
})

test('Guest counter sessions are short-lived, non-identifying and do not grant citizen authentication', () => {
  assert.match(sql, /CREATE TABLE IF NOT EXISTS citizen_counter_sessions/)
  assert.doesNotMatch(sql, /citizen_counter_sessions\s*\([^;]*citizen_id/)
  assert.match(counterAPI, /randomBytes\(10\)/)
  assert.match(counterAPI, /'public_counter_session_start'/)
  assert.match(counterAPI, /setCounterCookie/)
  const publicApi = read('../../../modules/xa/db/33-citizen-api-public.sql')
  const start = publicApi.slice(publicApi.indexOf('FUNCTION api.public_counter_session_start(')).split('END $$;')[0]
  assert.match(start, /now\(\) \+ interval '15 minutes'/)
  assert.match(start, /published = true/)
  assert.match(counterGet, /'public_counter_session'/)
  assert.match(publicApi, /s\.expires_at > now\(\) AND s\.ended_at IS NULL AND p\.published = true/)
  assert.match(session, /httpOnly:true/)
  assert.match(counter, /không xác thực danh tính/)
  assert.match(counter, /Đăng nhập để tiếp tục/)
  assert.match(counter, /api\/procedures\/\$\{encodeURIComponent\(selected.value\)\}/)
  assert.doesNotMatch(counter, /\/api\/applications/)
  assert.match(read('../middleware/citizen.global.ts'), /\/tai-quay/)
  assert.match(read('../server/api/counter/sessions/[code].get.ts'), /không chứng minh danh tính/)
})
