// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { publicRpc } from '../../utils/identity'

export default defineEventHandler(async (event) => {
  const query = getQuery(event)
  const read = (name: string, max = 120) => {
    const value = query[name]
    if (value === undefined || value === '') return null
    if (typeof value !== 'string' || value.length > max)
      throw createError({ statusCode: 400, statusMessage: 'Bộ lọc không hợp lệ' })
    return value.trim() || null
  }
  const version = read('version', 64)
  if (version && !/^[a-f0-9]{64}$/.test(version))
    throw createError({ statusCode: 400, statusMessage: 'Phiên bản dữ liệu không hợp lệ' })
  setHeader(event, 'Cache-Control', 'no-store')
  const common = { p_version: version }
  switch (read('kind', 20) || 'info') {
    case 'info':
      return publicRpc('administrative_dataset_info', common)
    case 'provinces':
      return publicRpc('administrative_provinces', common)
    case 'wards': {
      const offset = read('offset', 6) || '0'
      if (!/^\d{1,6}$/.test(offset) || Number(offset) > 100000)
        throw createError({ statusCode: 400, statusMessage: 'Trang không hợp lệ' })
      return publicRpc('administrative_wards', {
        ...common,
        p_province: read('province', 2),
        p_query: read('q'),
        p_limit: 30,
        p_offset: Number(offset),
      })
    }
    case 'legacy':
      return publicRpc('administrative_resolve_address', {
        ...common,
        p_old_code: read('code', 5),
        p_old_name: read('name'),
        p_old_district: read('district'),
        p_old_province: read('oldProvince'),
      })
    default:
      throw createError({ statusCode: 400, statusMessage: 'Loại dữ liệu không hỗ trợ' })
  }
})
