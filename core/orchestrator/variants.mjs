// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'

const name = /^[a-z][a-z0-9_-]{0,62}$/
export function loadVariants(resource, root, models) {
  const variants = resource.variants || []
  if (!Array.isArray(variants)) throw new Error('variants must be an array')
  const keys = new Set([resource.processKey])
  const selectors = new Set()
  return variants.map((v) => {
    if (
      !v ||
      !name.test(v.variable || '') ||
      !Object.hasOwn(resource.variables || {}, v.variable) ||
      !name.test(v.value || '') ||
      !name.test(v.processKey || '') ||
      keys.has(v.processKey) ||
      selectors.has(`${v.variable}:${v.value}`)
    )
      throw new Error('Invalid or duplicate workflow variant')
    keys.add(v.processKey)
    selectors.add(`${v.variable}:${v.value}`)
    const model = models.find((xml) => new RegExp(`<process\\s[^>]*id="${v.processKey}"`).test(xml))
    if (!model || !resource.final.every((f) => new RegExp(`<endEvent\\s[^>]*id="${f}"`).test(model)))
      throw new Error(`Missing model/final state for ${v.processKey}`)
    let decisions = []
    if (v.decision) {
      if (!/^packs\/[a-z0-9-]+\/decision\.json$/.test(v.decision)) throw new Error('Invalid decision path')
      const data = JSON.parse(readFileSync(join(root, v.decision), 'utf8'))
      const xml = readFileSync(join(root, v.decision.replace(/\.json$/, '.dmn')))
      if (
        data.sha256 !== createHash('sha256').update(xml).digest('hex') ||
        !Array.isArray(data.rules) ||
        !data.rules.length ||
        !data.rules.every((r) => name.test(r.action || '') && name.test(r.role || '') && typeof r.allow === 'boolean')
      )
        throw new Error('Invalid or stale decision table')
      decisions = data.rules
    }
    return { ...v, decisions }
  })
}

// Existing task always wins; never migrate an in-flight instance silently.
export function selectProcess(resource, item, existingKey) {
  if (existingKey) return existingKey
  if (item.status !== 'submitted') return resource.processKey
  return (
    (resource.variants || []).find((v) => item[resource.variables[v.variable]] === v.value)?.processKey ||
    resource.processKey
  )
}

// Restricted DMN FIRST rules: action and one role literal, true/false output. Unmatched actions pass through
// the existing BPMN and SQL authorization unless that action is governed by the decision table (fail closed).
export function filterActions(resource, processKey, actions, roles) {
  const rules = (resource.variants || []).find((v) => v.processKey === processKey)?.decisions || []
  return actions.filter((action) => {
    const relevant = rules.filter((r) => r.action === action)
    return !relevant.length || roles.some((role) => relevant.find((r) => r.role === role)?.allow === true)
  })
}
