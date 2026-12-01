// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { iotRpc } from '../../utils/iot-api'
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const v = await readBody(event)
  if (
    !v ||
    typeof v.p_device !== 'string' ||
    !/^[A-Z0-9-]{1,48}$/.test(v.p_device) ||
    !['temperature', 'humidity', 'water', 'pm25'].includes(v.p_kind) ||
    typeof v.p_label !== 'string' ||
    typeof v.p_location !== 'string' ||
    v.p_label.length > 100 ||
    v.p_location.length > 100 ||
    typeof v.p_enabled !== 'boolean' ||
    ![v.p_normal, v.p_threshold, v.p_interval, v.p_cooldown].every(Number.isFinite) ||
    (v.p_manual !== null && !Number.isFinite(v.p_manual))
  )
    throw createError({ statusCode: 400, statusMessage: 'Cấu hình thiết bị không hợp lệ' })
  return iotRpc(event, 'iot_device_config', {
    p_device: v.p_device,
    p_kind: v.p_kind,
    p_label: v.p_label,
    p_location: v.p_location,
    p_normal: v.p_normal,
    p_threshold: v.p_threshold,
    p_manual: v.p_manual,
    p_enabled: v.p_enabled,
    p_interval: v.p_interval,
    p_cooldown: v.p_cooldown,
  })
})
