// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Tính toán biểu đồ của Trung tâm điều hành (utils/ops-chart.ts, bản gốc packages/ui/ops-chart.ts).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { niceScale, formatDay, formatDuration, statusLabel, barPercents, buildTrend } from '../utils/ops-chart.ts'

test('Thang đo tròn số, đủ vạch, không chia cho 0', () => {
  assert.deepEqual(niceScale(0), { max: 1, ticks: [0, 1] })
  assert.deepEqual(niceScale(3).max, 5)
  assert.deepEqual(niceScale(7).max, 10)
  assert.deepEqual(niceScale(17), { max: 20, ticks: [0, 4, 8, 12, 16, 20] })
  assert.equal(niceScale(130).max, 200)
  assert.equal(niceScale(Number.NaN).max, 1)
})

test('Định dạng ngày, thời lượng, trạng thái', () => {
  assert.equal(formatDay('2026-11-28'), '28/11')
  assert.equal(formatDuration(null), '—')
  assert.equal(formatDuration(-1), '—')
  assert.equal(formatDuration(0.5), '30 phút')
  assert.equal(formatDuration(5.25), '5,3 giờ')
  assert.equal(formatDuration(103.6), '4,3 ngày')
  assert.equal(statusLabel('processing'), 'Đang xử lý')
  assert.equal(statusLabel('trang-thai-cua-goi-khac'), 'trang-thai-cua-goi-khac')
})

test('Độ dài thanh theo giá trị lớn nhất; phần trăm so với 100', () => {
  assert.deepEqual(barPercents([2, 4, 1]), [50, 100, 25])
  assert.deepEqual(barPercents([0, 0]), [0, 0])
  assert.deepEqual(barPercents([50, 11.1], '%'), [50, 11.1])
  assert.deepEqual(barPercents([120], '%'), [100])
})

test('Biểu đồ xu hướng: đủ điểm, nằm trong khung, nhãn ngày đầu và cuối', () => {
  const daily = Array.from({ length: 30 }, (_, i) => ({
    day: `2026-11-${String(i + 1).padStart(2, '0')}`,
    new: i % 5,
    finished: i % 3,
  }))
  const t = buildTrend(daily, 720, 240)
  assert.equal(t.points.length, 30)
  for (const p of t.points) {
    assert.ok(p.x >= t.plot.left && p.x <= t.plot.right)
    assert.ok(p.yNew >= t.plot.top && p.yNew <= t.plot.bottom)
  }
  assert.equal(t.points[0].x, t.plot.left)
  assert.equal(t.points.at(-1).x, t.plot.right)
  assert.equal(t.labels[0].text, '01/11')
  assert.equal(t.labels.at(-1).text, '30/11')
  assert.ok(t.labels.length <= 9)
  for (let i = 1; i < t.labels.length; i++) assert.ok(t.labels[i].x - t.labels[i - 1].x >= 48, 'nhãn không chồng nhau')
  // Khổ điện thoại: ít nhãn hơn, vẫn không chồng nhau, vẫn có ngày cuối.
  const narrow = buildTrend(daily, 340, 200)
  assert.ok(narrow.labels.length >= 2 && narrow.labels.length <= 5)
  assert.equal(narrow.labels.at(-1).text, '30/11')
  for (let i = 1; i < narrow.labels.length; i++) assert.ok(narrow.labels[i].x - narrow.labels[i - 1].x >= 48)
  assert.match(t.newLine, /^M36 /)
  assert.match(t.newArea, /Z$/)
  assert.equal(t.ticks.at(-1).value, 5)
})

test('Biểu đồ xu hướng chịu được dữ liệu rỗng hoặc một ngày', () => {
  const empty = buildTrend([])
  assert.equal(empty.points.length, 0)
  assert.equal(empty.newArea, '')
  const one = buildTrend([{ day: '2026-11-28', new: 3, finished: 1 }])
  assert.equal(one.points.length, 1)
  assert.equal(one.labels.length, 1)
})
