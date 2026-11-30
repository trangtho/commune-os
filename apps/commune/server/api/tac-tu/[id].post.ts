// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Duyệt hoặc từ chối một đề xuất của tác tử. Lõi kiểm tra đơn vị, vai trò người duyệt, rồi gọi hàm hành động của gói
// bằng token của cán bộ này và ghi sổ ghi nhận.
import { z } from 'zod'
import { coreRpc } from '../../utils/core-api'
import { validate } from '../../utils/validation'

const schema = z.object({ approve: z.boolean(), note: z.string().trim().max(500).optional() })

export default defineEventHandler(async (event) => {
  const id = getRouterParam(event, 'id') || ''
  if (!/^[0-9a-f-]{36}$/i.test(id)) throw createError({ statusCode: 400, statusMessage: 'Mã đề xuất không hợp lệ' })
  const body = validate(schema, await readBody(event))
  return coreRpc(event, 'agent_decide', { p_id: id, p_approve: body.approve, p_note: body.note || null })
})
