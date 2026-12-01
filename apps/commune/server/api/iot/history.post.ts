// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { iotRpc } from '../../utils/iot-api'
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const v = await readBody(event)
  const a = typeof v?.p_start === 'string' ? Date.parse(v.p_start) : NaN
  const b = typeof v?.p_end === 'string' ? Date.parse(v.p_end) : NaN
  if (!Number.isFinite(a) || !Number.isFinite(b) || b <= a || b - a > 31 * 86400000)
    throw createError({ statusCode: 400, statusMessage: 'Chọn khoảng thời gian tối đa 31 ngày' })
  return iotRpc(event, 'iot_history_request', { p_start: new Date(a).toISOString(), p_end: new Date(b).toISOString() })
})
