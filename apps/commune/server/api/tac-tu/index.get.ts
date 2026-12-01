// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Tác tử AI có người duyệt: đề xuất đang chờ và quyết định gần đây của đơn vị (RLS của lõi lọc theo đơn vị), cùng
// danh sách tác tử của các gói đơn vị đang dùng (core/db/init/14-tac-tu.sql).
import { coreGet, coreRpc } from '../../utils/core-api'

const FIELDS =
  'id,agent,agent_title,approver,ref_id,title,reason,ai_note,status,created_at,decided_at,decided_by_name,decision_note,error'

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const [pending, recent, agents] = await Promise.all([
    coreGet<unknown[]>(event, `/agent_proposals?select=${FIELDS}&status=eq.pending&order=created_at.asc&limit=100`),
    coreGet<unknown[]>(
      event,
      `/agent_proposals?select=${FIELDS}&status=neq.pending&order=decided_at.desc.nullslast&limit=20`,
    ),
    coreRpc<unknown[]>(event, 'agent_overview', {}),
  ])
  return { pending, recent, agents }
})
