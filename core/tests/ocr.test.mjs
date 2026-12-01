// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Dịch vụ OCR của lõi (core/ocr): gộp đầu ra TSV của Tesseract thành dòng chữ kèm độ tin cậy.
import test from 'node:test'
import assert from 'node:assert/strict'
import { parseTsv } from '../ocr/server.mjs'

const row = (level, block, par, line, word, conf, text) =>
  [level, 1, block, par, line, word, 0, 0, 10, 10, conf, text].join('\t')

test('OCR: gộp từ theo dòng, độ tin cậy trung bình theo từ, bỏ từ rỗng và dòng không phải từ', () => {
  const tsv = [
    'level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext',
    row(4, 1, 1, 1, 0, -1, ''),
    row(5, 1, 1, 1, 1, 90, 'Ngày'),
    row(5, 1, 1, 1, 2, 80, 'sinh:'),
    row(5, 1, 1, 1, 3, 100, '01/02/1990'),
    row(5, 1, 1, 2, 1, 70, 'Xã'),
    row(5, 1, 1, 2, 2, -1, ''),
    row(5, 1, 1, 2, 3, 50, 'A'),
  ].join('\n')
  const out = parseTsv(tsv)
  assert.deepEqual(out.lines, [
    { text: 'Ngày sinh: 01/02/1990', confidence: 0.9 },
    { text: 'Xã A', confidence: 0.6 },
  ])
  assert.equal(out.text, 'Ngày sinh: 01/02/1990\nXã A')
  assert.equal(out.confidence, 0.78)
})

test('OCR: ảnh không có chữ trả rỗng, không lỗi', () => {
  assert.deepEqual(parseTsv('level\tpage_num\n'), { text: '', lines: [], confidence: 0 })
})
