// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
export const catalogSchema = {
  $schema: 'https://json-schema.org/draft/2020-12/schema',
  type: 'object',
  additionalProperties: false,
  required: ['schema_version', 'source', 'generated_at', 'license', 'items'],
  properties: {
    schema_version: { const: '1.0.0' },
    source: { type: 'string' },
    generated_at: { type: 'string', format: 'date-time' },
    license: { type: ['string', 'null'] },
    items: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        required: ['code', 'title', 'category', 'version', 'sla_days', 'updated_at', 'documents'],
        properties: {
          code: { type: 'string' },
          title: { type: 'string' },
          category: { type: 'string' },
          version: { type: 'string' },
          sla_days: { type: 'integer', minimum: 0 },
          updated_at: { type: 'string', format: 'date-time' },
          documents: {
            type: 'array',
            items: {
              type: 'object',
              additionalProperties: false,
              required: ['code', 'name', 'required'],
              properties: { code: { type: 'string' }, name: { type: 'string' }, required: { type: 'boolean' } },
            },
          },
        },
      },
    },
  },
}
// CSV cells use quoting and formula neutralisation, even for admin-authored titles.
export function csvCell(value) {
  let text = String(value ?? '')
  if (/^[\s\u0000-\u001f]*[=+@-]|^[\t\r\n]/.test(text)) text = "'" + text
  return '"' + text.replace(/"/g, '""') + '"'
}
export function catalogCsv(items) {
  const fields = ['code', 'title', 'category', 'version', 'sla_days', 'updated_at']
  return (
    '\ufeff' +
    [fields.join(','), ...items.map((item) => fields.map((field) => csvCell(item[field])).join(','))].join('\r\n') +
    '\r\n'
  )
}
