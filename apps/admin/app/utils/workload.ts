// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
export type WorkDay = { day: string; arrivals: number; completions: number }

// Scenario, not a guaranteed forecast. Closed days only; manually supplied starting queue and per-person capacity.
export function simulateWorkload(days: WorkDay[], starting: number, people: number, capacity: number, horizon = 7) {
  const values = [starting, people, capacity, horizon]
  if (values.some((v) => !Number.isFinite(v) || v < 0 || v > 1000000)) return null
  if (horizon > 30 || !Number.isInteger(horizon) || !Number.isInteger(people)) return null
  const history = days.slice(-28)
  if (history.length < 7 || history.some((d) => !Number.isFinite(d.arrivals) || d.arrivals < 0)) return null
  if (history.every((d) => d.arrivals === 0)) return null
  const average = history.reduce((sum, d) => sum + d.arrivals, 0) / history.length
  const throughput = people * capacity
  const training = history.slice(0, -7)
  const heldOut = history.slice(-7)
  const trainingMean = training.length >= 7 ? training.reduce((sum, d) => sum + d.arrivals, 0) / training.length : null
  const backtestMae =
    trainingMean === null ? null : heldOut.reduce((sum, d) => sum + Math.abs(d.arrivals - trainingMean), 0) / 7
  let queue = starting
  const points = Array.from({ length: horizon }, (_, i) => {
    queue = Math.max(0, queue + average - throughput)
    return { day: i + 1, backlog: Math.ceil(queue) }
  })
  return { average, throughput, points, historyDays: history.length, backtestMae }
}
