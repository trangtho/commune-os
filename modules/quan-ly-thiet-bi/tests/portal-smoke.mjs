// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Chỉ chạy trên máy demo sau make iot-portal-demo và make iot-up.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const env = Object.fromEntries(readFileSync('.env', 'utf8').split(/\r?\n/)
  .filter(l => /^[A-Z_][A-Z0-9_]*=/.test(l)).map(l => {
    const i = l.indexOf('=')
    return [l.slice(0, i), l.slice(i+1).trim().replace(/^(["'])(.*)\1$/, '$2')]
  }))
const base = `http://127.0.0.1:${env.COMMUNE_PORT || 3002}`
const pass = process.env.DEMO_PASSWORD || 'Demo@2026!'
const request = (path, options = {}) => fetch(base + path, { ...options, signal: AbortSignal.timeout(15000), redirect: 'manual' })
assert.equal((await request('/api/iot')).status, 401, 'API phải từ chối khách')
const login = await request('/api/auth/login', {
  method: 'POST', headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ username: 'nhanvien.quan-ly-thiet-bi-thu', password: pass }),
})
assert.equal(login.status, 200, 'đăng nhập đơn vị bật cả xa và IT/OT')
const session = await login.json()
assert.equal(session.authenticated, true)
assert.ok(!('access_token' in session) && !('refresh_token' in session))
const cookies = login.headers.getSetCookie()
assert.ok(cookies.some(c => /httponly/i.test(c)))
const headers = { cookie: cookies.map(c => c.split(';')[0]).join('; ') }
try {
  const enabled = await request('/api/iot/enabled', { headers })
  assert.equal(enabled.status, 200)
  assert.equal((await enabled.json()).enabled, true)
  const snapshot = await request('/api/iot', { headers })
  assert.equal(snapshot.status, 200)
  const data = await snapshot.json()
  assert.ok(Array.isArray(data.inventory) && data.inventory.length > 0, 'Có thiết bị đã đăng ký')
  assert.ok(data.devices.every(d => d.tenant_code === 'quan-ly-thiet-bi-thu'))
  const page = await request('/thiet-bi', { headers })
  assert.equal(page.status, 200, 'Tải lại trang có phiên hợp lệ')
  await page.text()
  const forbidden = await request('/api/iot/retention', {
    method: 'POST', headers: { ...headers, 'content-type': 'application/json' },
    body: JSON.stringify({ p_days: 7 }),
  })
  assert.equal(forbidden.status, 403, 'Cán bộ không được sửa retention')
  const csrf = await request('/api/iot/retention', {
    method: 'POST', headers: { ...headers, origin: 'https://example.invalid', 'content-type': 'application/json' },
    body: '{}',
  })
  assert.equal(csrf.status, 403, 'Chặn yêu cầu khác nguồn')
} finally {
  await request('/api/auth/logout', { method: 'POST', headers }).catch(() => {})
}
console.log('ĐẠT: Kênh cán bộ xã, phiên HttpOnly, API IT/OT, quyền và cách ly đơn vị')
