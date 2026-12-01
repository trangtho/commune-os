// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8')
const migration = read('../../../modules/xa/db/07-citizen-handoff-support.sql')
const compose = read('../../../docker-compose.yml')
const manifest = read('../../../modules/xa/module.json')
const handoff = read('../server/api/applications/[id]/handoff/index.post.ts')
// Phía cán bộ là API của lõi (gọi qua cổng /rest bằng token Keycloak), không nằm trong Kênh người dân.
const staffApi = read('../../../modules/xa/db/26-citizen-staff-api.sql')
const filesService = read('../../../core/files/server.mjs')
const ticketNew = read('../server/api/tickets/index.post.ts')
const ticketReply = read('../server/api/tickets/[id]/reply.post.ts')
test('handoff code is random, hashed, expires, and can only be issued for an owned draft', () => {
  assert.match(handoff, /randomBytes\(24\)/)
  assert.match(handoff, /createHash\('sha256'\)/)
  assert.match(handoff, /citizenRpc<[^>]+>\(event,'citizen_case_handoff_create'/)
  const caseApi = read('../../../modules/xa/db/28-citizen-api-case.sql')
  assert.match(caseApi, /v_status <> 'draft'/)
  assert.match(caseApi, /now\(\) \+ interval '15 minutes'/)
  assert.match(caseApi, /p_code_hash, ''\) !~ '\^\[0-9a-f\]\{64\}\$'/)
  assert.match(migration, /code_hash text NOT NULL UNIQUE/)
  assert.match(migration, /redeemed_at IS NOT NULL/)
  assert.match(migration, /FOR UPDATE/)
  assert.match(migration, /h\.tenant_id<>p_tenant/)
  assert.match(staffApi, /FUNCTION api\.redeem_citizen_handoff/)
  assert.match(staffApi, /citizen_staff_redeem_handoff\(encode\(sha256/)
})
test('staff functions take tenant and staff identity from the signed Keycloak token, not headers', () => {
  assert.match(staffApi, /CASE WHEN p_leader THEN public\.require_leader\(\) ELSE public\.require_staff\(\) END/)
  assert.match(staffApi, /public\.current_staff_id\(\)/)
  assert.match(staffApi, /GRANT EXECUTE ON FUNCTION %s TO "commune-app"/)
  assert.match(staffApi, /REVOKE ALL ON FUNCTION %s FROM PUBLIC/)
  assert.doesNotMatch(compose, /CITIZEN_STAFF_BRIDGE_TOKEN/)
  assert.match(manifest, /26-citizen-staff-api\.sql/)
  assert.match(migration, /citizen_staff_handoff_document/)
  assert.match(staffApi, /FUNCTION api\.citizen_handoff_document/)
  // Dịch vụ tệp của lõi không biết gói xã: đường dẫn tải giấy tờ trong mã chuyển hồ sơ do gói xã khai báo ("files").
  assert.match(
    manifest,
    /"path": "handoffs\/\{handoffId:uuid\}\/documents\/\{documentId:uuid\}", "rpc": "citizen_handoff_document"/,
  )
  assert.doesNotMatch(filesService, /citizen_handoff_document/)
  assert.match(migration, /redeemed_at>now\(\)-interval '2 hours'/)
})
test('support tickets have account scoped access, immutable staff status for citizens, and conversation history', () => {
  assert.match(migration, /citizen_support_tickets FORCE ROW LEVEL SECURITY/)
  assert.match(migration, /citizen_support_ticket_events FORCE ROW LEVEL SECURITY/)
  assert.match(migration, /CREATE POLICY citizen_ticket_owner_create/)
  assert.match(migration, /CREATE POLICY citizen_ticket_event_read/)
  assert.match(ticketNew, /citizenRpc\(event,'citizen_ticket_create'/)
  assert.match(ticketNew, /applicationId/)
  assert.match(ticketReply, /'citizen_ticket_reply'/)
  assert.match(
    read('../../../modules/xa/db/31-citizen-api-support.sql'),
    /public\.citizen_reply_support_ticket\(p_ticket_id/,
  )
  assert.match(migration, /WHEN t.status='waiting_citizen'/)
  assert.match(staffApi, /FUNCTION api\.update_citizen_support_ticket/)
  assert.match(staffApi, /citizen_staff_update_support_ticket\(p_ticket_id, v_tenant, public\.current_staff_id\(\)/)
  assert.match(migration, /INSERT INTO citizen_notifications\(citizen_id,tenant_id,category,title,body\)/)
})
test('citizen interface keeps main layout and links cases to handoff and ticket history', () => {
  const layout = read('../layouts/default.vue')
  assert.match(layout, /\/chuyen-tiep/)
  assert.match(layout, /\/yeu-cau-ho-tro/)
  assert.match(read('../pages/ho-so/[id]/index.vue'), /chuyen-tiep\?case=/)
  assert.match(read('../pages/chuyen-tiep.vue'), /Mã chỉ có hiệu lực 15 phút/)
  assert.match(read('../pages/yeu-cau-ho-tro/index.vue'), /Yêu cầu của tôi/)
  assert.match(read('../pages/yeu-cau-ho-tro/[id].vue'), /Lịch sử trao đổi/)
})
test('handoff and ticket security checks are included in database regression suite', () => {
  const sql = read('../../../modules/xa/db/tests/citizen-handoff-support.sql')
  assert.match(sql, /Cross-tenant/)
  assert.match(sql, /Handoff replay/)
  assert.match(sql, /ROLLBACK;/)
  assert.match(read('../../../Makefile'), /handoff-support-test:/)
  assert.match(manifest, /07-citizen-handoff-support\.sql/)
})
