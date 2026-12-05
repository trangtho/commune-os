// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
export type WorkDay = { day: string; arrivals: number; completions: number }
export type WorkloadResult = {
  average: number
  throughput: number
  points: { day: number; backlog: number }[]
  historyDays: number
  backtestMae: number | null
}
export function simulateWorkload(
  days: WorkDay[],
  starting: number,
  people: number,
  capacity: number,
  horizon?: number,
): WorkloadResult | null
