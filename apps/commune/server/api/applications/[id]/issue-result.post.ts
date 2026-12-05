// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { requireStaff } from '../../../utils/session'
export default defineEventHandler(async (event) => {
  const actor = await requireStaff(event)
  if (actor.role !== 'admin') throw createError({ statusCode: 403, statusMessage: 'Chỉ lãnh đạo được phát hành' })
  if (String(useRuntimeConfig(event).resultIssueEnabled) !== 'true')
    throw createError({ statusCode: 503, statusMessage: 'Chưa bật dịch vụ ký thử nghiệm' })
  const id = String(getRouterParam(event, 'id') || '')
  if (!/^[A-Za-z0-9_-]{1,100}$/.test(id)) throw createError({ statusCode: 404 })
  const input = await readBody(event)
  if (input?.confirmed !== true)
    throw createError({ statusCode: 400, statusMessage: 'Cần xác nhận phát hành bản demo' })
  const res = await fetch(`http://results-signer:3000/results/${encodeURIComponent(id)}/issue`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${actor.token}` },
    redirect: 'error',
    signal: AbortSignal.timeout(20000),
  }).catch(() => null)
  if (!res?.ok)
    throw createError({
      statusCode: res && [401, 403, 404, 409].includes(res.status) ? res.status : 503,
      statusMessage: 'Không thể phát hành phiếu ký thử nghiệm',
    })
  setHeader(event, 'Cache-Control', 'no-store')
  return { issued: true, demo: true }
})
