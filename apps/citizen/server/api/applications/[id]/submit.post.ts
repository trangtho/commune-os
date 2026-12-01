// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Nộp hồ sơ. Kênh người dân kiểm tra biểu mẫu và số điện thoại của bản nháp đã lưu; lõi
// (api.citizen_application_submit) khóa thủ tục và hồ sơ, kiểm tra bản nháp chưa đổi kể từ lúc kiểm tra,
// phiên bản thủ tục đã xác nhận, xã còn mở thủ tục, tuyến tiếp nhận, người kê khai hoặc quyền đại diện,
// đủ giấy tờ bắt buộc (Poka-yoke), rồi mới chuyển trạng thái và ghi sự kiện, thông báo.
import { validateProcedureForm } from '../../../../shared/procedure-forms'
import { phoneIssue } from '../../../../shared/identity-validation'
import { citizenRpc } from '../../../utils/identity'
import { requireCitizen } from '../../../utils/session'
type Draft = {
  procedure_id: string
  status: string
  form_data: Record<string, unknown> | null
  applicant_phone: string | null
  updated_at: string
}
export default defineEventHandler(async (event) => {
  requireCitizen(event)
  const id = String(getRouterParam(event, 'id') || '')
  const body = await readBody(event)
  if (body?.confirmed !== true)
    throw createError({ statusCode: 400, statusMessage: 'Bạn phải xác nhận thông tin trước khi nộp' })
  const draft = await citizenRpc<Draft>(event, 'citizen_application_draft', { p_application_id: id })
  if (draft.status !== 'draft')
    throw createError({ statusCode: 409, statusMessage: 'Hồ sơ không ở trạng thái bản nháp' })
  const issues = validateProcedureForm(draft.procedure_id, draft.form_data || {})
  if (issues.length) throw createError({ statusCode: 422, statusMessage: issues[0].message })
  if (phoneIssue(draft.applicant_phone || ''))
    throw createError({ statusCode: 422, statusMessage: 'Số điện thoại liên hệ chưa hợp lệ.' })
  return citizenRpc(event, 'citizen_application_submit', {
    p_application_id: id,
    p_expected_updated_at: draft.updated_at,
  })
})
