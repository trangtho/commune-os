// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { simulateWorkload } from '../../apps/admin/app/utils/workload.mjs'

const history = Array.from({ length: 14 }, (_, i) => ({ day: String(i), arrivals: 10, completions: 8 }))
test('Forecast distinguishes constrained and adequate capacity', () => {
  assert.equal(simulateWorkload(history, 20, 2, 4).points.at(-1).backlog, 34)
  assert.equal(simulateWorkload(history, 20, 2, 4).backtestMae, 0)
  assert.equal(simulateWorkload(history, 20, 3, 5).points.at(-1).backlog, 0)
})
test('Forecast rejects insufficient history and invalid inputs', () => {
  assert.equal(simulateWorkload(history.slice(0, 6), 0, 1, 1), null)
  assert.equal(simulateWorkload(history, -1, 1, 1), null)
  assert.equal(simulateWorkload(history, 0, 1, Infinity), null)
})
