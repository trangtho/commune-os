// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
const read = p => readFileSync(new URL('../../'+p, import.meta.url), 'utf8')
const mod = 'modules/quan-ly-thiet-bi/'
test('Gói IT/OT khai báo qua SDK, lõi không chứa nghiệp vụ riêng', () => {
  const manifest = JSON.parse(read(mod+'module.json'))
  assert.equal(manifest.name, 'quan-ly-thiet-bi')
  assert.equal(manifest.workflows[0].statusRpc, 'quan_ly_thiet_bi_item_status')
  for (const file of manifest.db) {
    const sql = read(mod+file)
    assert.doesNotMatch(sql, /\b(?:xa|nghi_phep)\s*\./)
  }
  for (const file of ['core/orchestrator/server.mjs','core/accounts/server.mjs','core/files/server.mjs','core/db/migrate.sh','core/gateway/apisix.yaml','core/identity/realm/communeos-realm.json','docker-compose.yml']) {
    assert.doesNotMatch(read(file), /quan-ly-thiet-bi|quan_ly_thiet_bi|iot_snapshot/, file)
  }
})
test('Giao diện xã giữ ranh giới hai gói; BFF không nhận tenant và token từ client', () => {
  assert.match(read('apps/commune/server/api/auth/login.post.ts'), /!modules\.includes\('xa'\)/)
  const adapter = read('apps/commune/server/utils/iot-api.ts')
  assert.match(adapter, /modules\.includes\('xa'\) && modules\.includes\('quan-ly-thiet-bi'\)/)
  assert.match(adapter, /await requireIot\(event\)/)
  assert.match(adapter, /Authorization: `Bearer \$\{actor\.token\}`/)
  for (const route of ['index.get','config.post','retention.post','history.get','history.post']) {
    assert.match(read('apps/commune/server/api/iot/'+route+'.ts'), /return iotRpc\(/)
  }
  assert.match(read('apps/commune/server/api/iot/actions.post.ts'), /return iotWorkflow\(/)
  assert.doesNotMatch(read('apps/commune/server/utils/iot-api.ts'), /PGPASSWORD|POSTGRES_PASSWORD|from ['"]pg['"]/)
  assert.match(read('apps/admin/server/api/giam-sat/index.get.ts'), /await adminSession\.token\(event\)/)
})
test('Gói chạy độc lập qua API, demo giao diện là lựa chọn rõ ràng', () => {
  const script = read(mod+'test.sh')
  assert.match(script, /demo_accounts\.py/)
  assert.match(read(mod+'runtime/demo_accounts.py'), /wanted = \[MOD\] \+ \(\['xa'\] if with_xa else \[\]\)/)
  assert.match(script, /IOT_WITH_XA:-0/)
  assert.match(read('Makefile'), /IOT_WITH_XA=1 sh modules\/quan-ly-thiet-bi\/test\.sh/)
  assert.match(read(mod+'api-docs.yaml'), /\/workflow\/quan-ly-thiet-bi\/\{id\}\/actions:/)
  assert.match(read(mod+'api-docs.yaml'), /tokenUrl: \/docs\/token/)
})

// Compose overlays dùng docker-compose.yml ở gốc làm tệp đầu tiên: đường dẫn tương đối
// trong cả hai overlay được tính từ thư mục dự án, không phải thư mục chứa overlay.
test('Compose mở rộng đặt đúng phạm vi, giữ cấu hình lõi độc lập', () => {
  const root = new URL('../../', import.meta.url)
  const monitoring = 'core/monitoring/docker-compose.yml'
  const iot = mod+'docker-compose.yml'
  assert.ok(existsSync(new URL(monitoring, root)))
  assert.ok(existsSync(new URL(iot, root)))
  for (const name of ['iot', 'monitoring']) {
    assert.equal(existsSync(new URL(`docker-compose.${name}.yml`, root)), false)
  }
  assert.match(read('Makefile'), /MONITORING = \$\(COMPOSE\) -f docker-compose\.yml -f core\/monitoring\/docker-compose\.yml/)
  assert.match(read('Makefile'), /IOT = \$\(COMPOSE\) -f docker-compose\.yml -f modules\/quan-ly-thiet-bi\/docker-compose\.yml/)
  assert.match(read(monitoring), /\.\/core\/monitoring\/prometheus:/)
  assert.match(read(iot), /build: \.\/modules\/quan-ly-thiet-bi\/runtime/)
})
