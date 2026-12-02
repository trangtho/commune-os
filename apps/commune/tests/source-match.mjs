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

// Kiểm tra trực tiếp, không gọi assert.match sau khi đã ghi đè (Node có thể dựa vào chính hàm này khi tạo lỗi).
// Giữ nguyên regex đầu vào, kể cả lastIndex của regex global/sticky.
function sourceMatch(input, re, message) {
  if (typeof input === 'string' && re instanceof RegExp) {
    if (new RegExp(re.source, re.flags).test(input)) return undefined
    // Các phép kiểm tra theo dòng/biên chuỗi phải giữ nguyên khoảng trắng và ranh giới.
    if (!re.source.startsWith('^') && !re.source.endsWith('$')) {
      const compact = compactPattern(re)
      if (compact && compact.source !== '(?:)' && compact.test(compactText(input))) return undefined
    }
  }
  throw new assert.AssertionError({
    actual: input,
    expected: re,
    message,
    operator: 'match',
    stackStartFn: sourceMatch,
  })
}
for (const target of [assert, assert.strict]) target.match = sourceMatch
