// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'
import { runInNewContext } from 'node:vm'
import { loadVariants, selectProcess, filterActions } from '../orchestrator/variants.mjs'
import { csvCell, catalogCsv } from '../../apps/citizen/shared/open-catalog.mjs'
import { parseTsv } from '../ocr/server.mjs'

const root = resolve(import.meta.dirname, '../../modules/xa')
const module = JSON.parse(readFileSync(resolve(root, 'module.json'), 'utf8'))
const models = readdirSync(resolve(root, 'bpmn'))
  .filter((p) => p.endsWith('.bpmn20.xml'))
  .map((p) => readFileSync(resolve(root, 'bpmn', p), 'utf8'))
const resource = { ...module.workflows[0] }
resource.variants = loadVariants(resource, root, models)

test('Selects declared process only at submission; retains running process', () => {
  const item = { status: 'submitted', procedure_id: 'dang-ky-tam-vang' }
  assert.equal(selectProcess(resource, item), 'xu-ly-tam-vang-v1')
  assert.equal(selectProcess(resource, item, 'xu-ly-ho-so'), 'xu-ly-ho-so')
  assert.equal(selectProcess(resource, { ...item, status: 'processing' }), 'xu-ly-ho-so')
  assert.equal(selectProcess(resource, { ...item, procedure_id: 'other' }), 'xu-ly-ho-so')
})

test('Decision restricts completion by role; default process unchanged', () => {
  const actions = ['completed', 'supplement']
  assert.deepEqual(filterActions(resource, 'xu-ly-tam-vang-v1', actions, ['officer']), ['supplement'])
  assert.deepEqual(filterActions(resource, 'xu-ly-tam-vang-v1', actions, ['leader']), actions)
  assert.deepEqual(filterActions(resource, 'xu-ly-tam-vang-v1', actions, []), ['supplement'])
  assert.deepEqual(filterActions(resource, 'xu-ly-ho-so', actions, ['officer']), actions)
})

test('Rejects missing or duplicate process definitions', () => {
  assert.throws(() => loadVariants(resource, root, []))
  assert.throws(() =>
    loadVariants({ ...resource, variants: [...resource.variants, ...resource.variants] }, root, models),
  )
})

test('CSV quotes commas, quotes, and neutralizes formulas', () => {
  assert.equal(csvCell('=1+1'), '"\'=1+1"')
  assert.equal(csvCell('  @SUM(A1)'), '"\'  @SUM(A1)"')
  assert.equal(csvCell('A, "B"'), '"A, ""B"""')
  assert.ok(catalogCsv([{ code: 'demo', title: 'Mẫu', secret: 'DO_NOT_EXPORT' }]).includes('"demo","Mẫu"'))
  assert.ok(!catalogCsv([{ code: 'demo', secret: 'DO_NOT_EXPORT' }]).includes('DO_NOT_EXPORT'))
})

test('OCR retains existing contract and exposes line coordinates on request', () => {
  const tsv = [
    'level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext',
    '5\t1\t1\t1\t1\t1\t10\t20\t30\t10\t90\tHọ',
    '5\t1\t1\t1\t1\t2\t45\t18\t20\t15\t80\ttên',
  ].join('\n')
  assert.equal(parseTsv(tsv).lines[0].box, undefined)
  assert.ok(parseTsv(tsv, true).lines[0].box)
  assert.equal(parseTsv(tsv, true).lines[0].text, 'Họ tên')
})

test('Service worker never intercepts APIs, cross-origin, or non-GET; caches static allowlist only', async () => {
  const listeners = new Map()
  let precache = []
  const self = {
    location: { origin: 'https://example.test' },
    addEventListener: (name, handler) => listeners.set(name, handler),
  }
  runInNewContext(readFileSync(resolve(root, '../../apps/citizen/public/sw.js'), 'utf8'), {
    self,
    URL,
    Response,
    fetch: async () => {
      throw new Error('offline')
    },
    caches: {
      open: async () => ({
        addAll: async (paths) => {
          precache = [...paths]
        },
      }),
      match: async () => 'offline',
    },
  })
  let pending
  listeners.get('install')({
    waitUntil: (p) => {
      pending = p
    },
  })
  await pending
  assert.deepEqual(precache, ['/offline.html', '/images/pwa-192.png', '/images/pwa-512.png', '/manifest.webmanifest'])
  for (const [url, method] of [
    ['https://example.test/api/ho-so', 'GET'],
    ['https://other.test/offline.html', 'GET'],
    ['https://example.test/ho-so', 'POST'],
  ]) {
    listeners.get('fetch')({
      request: { url, method, mode: 'navigate' },
      respondWith: () => assert.fail('Unexpected intercept'),
    })
  }
  listeners.get('fetch')({
    request: { url: 'https://example.test/ho-so', method: 'GET', mode: 'navigate' },
    respondWith: (p) => {
      pending = p
    },
  })
  assert.equal(await pending, 'offline')
})
