// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { publicRpc } from '../../utils/identity'
import { catalogCsv } from '../../../shared/open-catalog.mjs'
export default defineEventHandler(async (event) => {
  const format = getQuery(event).format || 'json'
  if (format !== 'json' && format !== 'csv')
    throw createError({ statusCode: 400, statusMessage: 'Định dạng không hỗ trợ' })
  const dataset = await publicRpc<{ items: Record<string, unknown>[] }>('public_open_catalog')
  setHeader(event, 'Cache-Control', 'no-store')
  if (format === 'csv') {
    setHeader(event, 'Content-Type', 'text/csv; charset=utf-8')
    setHeader(event, 'Content-Disposition', 'attachment; filename="communeos-catalog.csv"')
    return catalogCsv(dataset.items)
  }
  return dataset
})
