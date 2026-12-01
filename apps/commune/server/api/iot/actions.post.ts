// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { requireStaff } from '../../utils/session'
import { iotWorkflow } from '../../utils/iot-api'
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const actor = await requireStaff(event)
  const input = await readBody(event)
  if (
    typeof input?.id !== 'string' ||
    !/^QLTB-[0-9]{8}-[0-9A-F]{6}$/.test(input.id) ||
    !['acknowledged', 'assigned', 'resolved', 'approved', 'rejected'].includes(input.action) ||
    !['submitted', 'acknowledged', 'assigned', 'resolved'].includes(input.expectedStatus) ||
    typeof input.note !== 'string' ||
    input.note.length > 500
  )
    throw createError({ statusCode: 400, statusMessage: 'Yêu cầu không hợp lệ' })
  if (
    (['assigned', 'approved', 'rejected'].includes(input.action) && actor.role !== 'admin') ||
    (['acknowledged', 'resolved'].includes(input.action) && actor.role !== 'officer')
  )
    throw createError({ statusCode: 403, statusMessage: 'Không có quyền thực hiện bước này' })
  return iotWorkflow(event, input.id, input.action, input.note, input.expectedStatus)
})
