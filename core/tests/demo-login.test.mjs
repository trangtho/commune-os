// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { demoLoginHint } from '../../apps/admin/server/utils/demo-login-hint.ts'

const env = {
  DEMO_MODE: 'true',
  ADMIN_DEMO_HINT_ENABLED: 'true',
  PORTAL_BIND_ADDRESS: '127.0.0.1',
  COMMUNEOS_DOMAIN: 'localhost',
  ADMIN_DEMO_HINT_USERNAME: 'test-only',
  ADMIN_DEMO_HINT_PASSWORD: 'fake-test-password',
}
const local = { host: 'localhost:3001' }
test('Admin demo hint is opt-in, local only and uses separate display credentials', () => {
  assert.deepEqual(demoLoginHint(env, local), { username: 'test-only', password: 'fake-test-password' })
  assert.deepEqual(demoLoginHint(env, { host: '127.0.0.1:3001' }), demoLoginHint(env, local))
  for (const override of [
    { ADMIN_DEMO_HINT_ENABLED: 'false' },
    { DEMO_MODE: 'false' },
    { PORTAL_BIND_ADDRESS: '0.0.0.0' },
    { COMMUNEOS_DOMAIN: 'example.com' },
    { PORTAL_PUBLIC_ORIGIN: 'https://example.com' },
    { COMPOSE_PROFILES: 'https' },
    { ADMIN_DEMO_HINT_PASSWORD: '', COMMUNEOS_ADMIN_PASSWORD: 'real-secret-not-for-display' },
  ]) {
    assert.equal(demoLoginHint({ ...env, ...override }, local), null)
  }
  assert.equal(demoLoginHint({}, local), null)
})
test('Reject nonlocal and proxied requests for Admin hint', () => {
  for (const headers of [
    { host: 'example.com' },
    { host: 'localhost.example.com' },
    {},
    { ...local, forwarded: 'for=1.2.3.4' },
    { ...local, 'x-forwarded-host': 'example.com' },
    { ...local, 'x-real-ip': '1.2.3.4' },
    { ...local, via: 'proxy' },
  ])
    assert.equal(demoLoginHint(env, headers), null)
})
test('Demo UI respects runtime switch and Admin hint is fetched without caching', () => {
  const read = (path) => readFileSync(new URL('../../' + path, import.meta.url), 'utf8')
  const compose = read('docker-compose.yml')
  assert.equal((compose.match(/NUXT_PUBLIC_DEMO_MODE: \$\{DEMO_MODE:-true\}/g) || []).length, 2)
  assert.match(read('apps/commune/pages/dang-nhap.vue'), /nhanvien\.quan-ly-thiet-bi-thu/)
  assert.match(read('apps/commune/pages/dang-nhap.vue'), /lanhdao\.quan-ly-thiet-bi-thu/)
  assert.match(
    read('apps/citizen/server/api/auth/methods.get.ts'),
    /String\(useRuntimeConfig\(\).public.demoMode\) === 'true'/,
  )
  assert.match(read('apps/admin/server/api/demo-login.get.ts'), /no-store, private/)
  assert.doesNotMatch(read('apps/admin/nuxt.config.ts'), /ADMIN_DEMO_HINT_PASSWORD|COMMUNEOS_ADMIN_PASSWORD/)
})
