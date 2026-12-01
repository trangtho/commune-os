// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { iotRpc } from '../../utils/iot-api'
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const body = await readBody(event)
  if (!Number.isInteger(body?.p_days) || body.p_days < 1 || body.p_days > 365)
    throw createError({ statusCode: 400, statusMessage: 'Số ngày phải từ 1 đến 365' })
  return iotRpc(event, 'iot_retention', { p_days: body.p_days })
})
