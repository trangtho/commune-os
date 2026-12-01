// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Ghép kết quả OCR của lõi (dòng chữ + độ tin cậy) với trường biểu mẫu: khớp nhãn không phân biệt dấu, hoa thường.
import test from 'node:test'
import assert from 'node:assert/strict'
import { matchOcrFields, normalizeLabel } from '../server/utils/ocr-fields.ts'

const fields = new Map([
  ['full_name', 'Họ và tên'],
  ['birth_date', 'Ngày sinh'],
  ['address', 'Nơi cư trú'],
])

test('OCR: dòng "nhãn: giá trị" thành gợi ý đúng trường, giữ độ tin cậy', () => {
  const out = matchOcrFields(
    [
      { text: 'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', confidence: 0.9 },
      { text: 'Họ và tên: NGUYEN VAN AN', confidence: 0.94 },
      { text: 'NGAY SINH : 01/02/1990', confidence: 0.81 },
      { text: 'Ghi chú: không thuộc biểu mẫu', confidence: 0.99 },
    ],
    fields,
  )
  assert.deepEqual(
    out.map((f) => [f.key, f.value, f.confidence]),
    [
      ['full_name', 'NGUYEN VAN AN', 0.94],
      ['birth_date', '01/02/1990', 0.81],
    ],
  )
})

test('OCR: nhiều dòng cùng trường thì lấy dòng tin cậy hơn; bỏ dòng không có giá trị', () => {
  const out = matchOcrFields(
    [
      { text: 'Nơi cư trú: Xa A', confidence: 0.4 },
      { text: 'Nơi cư trú: Xã A', confidence: 0.9 },
      { text: 'Họ và tên:', confidence: 0.99 },
    ],
    fields,
  )
  assert.deepEqual(out, [{ key: 'address', label: 'Nơi cư trú', value: 'Xã A', confidence: 0.9 }])
})

test('OCR: chuẩn hóa nhãn bỏ dấu, chữ đ, ký tự thừa', () => {
  assert.equal(normalizeLabel('  Địa chỉ (thường trú)  '), 'dia chi thuong tru')
})
