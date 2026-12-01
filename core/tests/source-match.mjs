// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Nạp trước khi chạy kiểm thử (node --import): nhiều bài kiểm thử đọc mã nguồn rồi so khớp biểu thức chính quy để giữ
// một quy tắc (ví dụ "chỉ gọi lõi qua cổng"). Các quy tắc đó không được phụ thuộc cách định dạng mã (make format).
//   assert.match: khớp nguyên văn; không khớp thì so lại trên dạng rút gọn của cả mã và biểu thức (bỏ khoảng trắng,
//     dấu chấm phẩy, dấu phẩy cuối, thống nhất dấu nháy, bỏ ngoặc quanh tham số đơn của hàm mũi tên).
//   assert.doesNotMatch giữ nguyên (so nguyên văn): dạng rút gọn nối cả tệp thành một dòng, ".*" sẽ khớp lan sang câu
//     lệnh khác và báo sai.
// Bản sao giống hệt ở apps/*/tests/source-match.mjs (ứng dụng dựng độc lập); make test-architecture kiểm tra đồng bộ.
import assert from 'node:assert'

const compactText = (s) =>
  s
    .replace(/\s+/g, '')
    .replace(/"/g, "'")
    .replace(/;/g, '')
    .replace(/,([)\]}>])/g, '$1')
    .replace(/\(([A-Za-z_$][\w$]*)\)=>/g, '$1=>')

const compactPattern = (re) => {
  const source = re.source
    .replace(/\\s[*+?]?/g, '')
    .replace(/ [*+?]/g, '')
    .replace(/ /g, '')
    .replace(/"/g, "'")
    .replace(/;/g, '')
    .replace(/\\\(([A-Za-z_$][\w$]*)\\\)=>/g, '$1=>')
  try {
    return new RegExp(source, re.flags)
  } catch {
    return null
  }
}

for (const target of [assert, assert.strict]) {
  const match = target.match.bind(target)
  target.match = (input, re, message) => {
    try {
      return match(input, re, message)
    } catch (e) {
      const compact = typeof input === 'string' && re instanceof RegExp ? compactPattern(re) : null
      if (compact && compact.test(compactText(input))) return undefined
      throw e
    }
  }
}
