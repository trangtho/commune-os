// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Ghép kết quả nhận dạng chữ của lõi (POST /ai/ocr: các dòng chữ kèm độ tin cậy) với các trường của biểu mẫu thủ tục.
// Dòng dạng "<nhãn>: <giá trị>" khớp nhãn trường (không phân biệt dấu, hoa thường) thì thành gợi ý cho trường đó.
// Chỉ là gợi ý: người dân tự kiểm tra, không tự ghi vào hồ sơ.

export type OcrBox = { x: number; y: number; width: number; height: number }
export type OcrLine = { text: string; confidence: number; box?: OcrBox }
export type OcrField = { key: string; label: string; value: string; confidence: number; box?: OcrBox }

export const normalizeLabel = (s: string) =>
  s
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/gi, 'd')
    .toLowerCase()
    .replace(/[^a-z0-9 ]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()

export function matchOcrFields(lines: OcrLine[], fields: Map<string, string>): OcrField[] {
  const wanted = [...fields]
    .map(([key, label]) => ({ key, label, norm: normalizeLabel(label) }))
    .filter((f) => f.norm.length >= 3)
  const found = new Map<string, OcrField>()
  for (const line of lines.slice(0, 300)) {
    const i = line.text.indexOf(':')
    if (i < 2) continue
    const left = normalizeLabel(line.text.slice(0, i))
    const value = line.text
      .slice(i + 1)
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, 200)
    if (!left || !value) continue
    const field = wanted.find(
      (f) => left === f.norm || left.endsWith(` ${f.norm}`) || (left.length >= 4 && f.norm.startsWith(left)),
    )
    if (!field) continue
    const confidence = Math.max(0, Math.min(1, Number(line.confidence) || 0))
    const old = found.get(field.key)
    if (!old || confidence > old.confidence)
      found.set(field.key, {
        key: field.key,
        label: field.label,
        value,
        confidence,
        ...(line.box && Object.values(line.box).every((n) => typeof n === 'number' && Number.isFinite(n) && n >= 0)
          ? { box: line.box }
          : {}),
      })
  }
  return [...found.values()].slice(0, 25)
}
