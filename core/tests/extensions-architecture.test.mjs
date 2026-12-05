// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  existsSync,
  readFileSync,
  mkdtempSync,
  writeFileSync,
  rmSync,
  statSync,
  mkdirSync,
  copyFileSync,
} from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { spawnSync } from 'node:child_process'
const read = (p) => readFileSync(new URL('../../' + p, import.meta.url), 'utf8')
const mod = 'modules/quan-ly-thiet-bi/'
test('Gói IT/OT khai báo qua SDK, lõi không chứa nghiệp vụ riêng', () => {
  const manifest = JSON.parse(read(mod + 'module.json'))
  assert.equal(manifest.name, 'quan-ly-thiet-bi')
  assert.equal(manifest.workflows[0].statusRpc, 'quan_ly_thiet_bi_item_status')
  for (const file of manifest.db) {
    const sql = read(mod + file)
    assert.doesNotMatch(sql, /\b(?:xa|nghi_phep)\s*\./)
  }
  for (const file of [
    'core/orchestrator/server.mjs',
    'core/accounts/server.mjs',
    'core/files/server.mjs',
    'core/db/migrate.sh',
    'core/gateway/apisix.yaml',
    'core/identity/realm/communeos-realm.json',
  ]) {
    assert.doesNotMatch(read(file), /quan-ly-thiet-bi|quan_ly_thiet_bi|iot_snapshot/, file)
  }
})
test('Giao diện xã giữ ranh giới hai gói; BFF không nhận tenant và token từ client', () => {
  assert.match(read('apps/commune/server/api/auth/login.post.ts'), /!modules\.includes\('xa'\)/)
  const adapter = read('apps/commune/server/utils/iot-api.ts')
  assert.match(adapter, /modules\.includes\('xa'\) && modules\.includes\('quan-ly-thiet-bi'\)/)
  assert.match(adapter, /await requireIot\(event\)/)
  assert.match(adapter, /Authorization: `Bearer \$\{actor\.token\}`/)
  for (const route of ['index.get', 'config.post', 'retention.post', 'history.get', 'history.post']) {
    assert.match(read('apps/commune/server/api/iot/' + route + '.ts'), /return iotRpc\(/)
  }
  assert.match(read('apps/commune/server/api/iot/actions.post.ts'), /return iotWorkflow\(/)
  assert.doesNotMatch(read('apps/commune/server/utils/iot-api.ts'), /PGPASSWORD|POSTGRES_PASSWORD|from ['"]pg['"]/)
  assert.match(read('apps/admin/server/api/giam-sat/index.get.ts'), /await adminSession\.token\(event\)/)
  // Chưa bật giám sát: một truy vấn thử, nhớ "chưa bật" một lúc; không gửi cả loạt truy vấn tới máy không tồn tại
  // (tra tên treo làm nghẽn DNS của Node, các lời gọi lõi khác quá hạn kết nối).
  assert.match(read('apps/admin/server/api/giam-sat/index.get.ts'), /unavailableUntil[\s\S]*query\('vector\(1\)'\)/)
})
test('Gói chạy độc lập qua API, demo giao diện là lựa chọn rõ ràng', () => {
  const script = read(mod + 'test.sh')
  assert.match(script, /demo_accounts\.py/)
  assert.match(read(mod + 'runtime/demo_accounts.py'), /wanted = \[MOD\] \+ \(\['xa'\] if with_xa else \[\]\)/)
  assert.match(script, /IOT_WITH_XA:-0/)
  assert.match(read('Makefile'), /IOT_WITH_XA=1 sh modules\/quan-ly-thiet-bi\/test\.sh/)
  assert.match(read(mod + 'api-docs.yaml'), /\/workflow\/quan-ly-thiet-bi\/\{id\}\/actions:/)
  assert.match(read(mod + 'api-docs.yaml'), /tokenUrl: \/docs\/token/)
})

// Compose chỉ chứa dây nối triển khai; các dịch vụ nghiệp vụ đều dùng profile iot.
test('Profile tùy chọn không thay đổi cấu hình lõi', () => {
  const root = new URL('../../', import.meta.url)
  const compose = read('docker-compose.yml')
  const service = (name) => {
    const start = compose.indexOf(`\n  ${name}:\n`)
    assert.ok(start >= 0, name)
    return compose.slice(start + 1).split(/\n(?=  [a-z][a-z0-9-]*:|[a-z][a-z0-9-]*:)/)[0]
  }
  for (const name of ['monitor-db-setup', 'postgres-exporter', 'blackbox', 'prometheus', 'alertmanager', 'grafana']) {
    assert.match(service(name), /profiles: \[monitoring\]/)
  }
  for (const name of ['iot-db-setup', 'mqtt', 'iot-worker', 'iot-simulator', 'iot-cold-storage']) {
    assert.match(service(name), /profiles: \[iot\]/)
  }
  assert.match(service('node-exporter'), /profiles: \[linux-metrics\]/)
  assert.match(service('identity'), /KC_METRICS_ENABLED: "true"/)
  assert.match(service('admin'), /NUXT_MONITORING_URL: http:\/\/prometheus:9090/)
  for (const name of ['identity', 'admin']) {
    assert.doesNotMatch(service(name), /profiles:|depends_on:[\s\S]*?^      (prometheus|grafana|iot-worker):/m)
  }
  for (const file of [
    'core/monitoring/docker-compose.yml',
    mod + 'docker-compose.yml',
    'core/monitoring/configure.py',
  ]) {
    assert.equal(existsSync(new URL(file, root)), false, file)
  }
  assert.match(read('Makefile'), /MONITORING = \$\(COMPOSE\) --profile monitoring/)
  assert.match(read('Makefile'), /IOT = \$\(COMPOSE\) --profile iot/)
  assert.match(service('iot-worker'), /build: \.\/modules\/quan-ly-thiet-bi\/runtime/)
  assert.match(service('prometheus'), /\.\/core\/monitoring\/prometheus:/)
})

// Thực thi đúng đoạn chọn dịch vụ trong workflow với Compose giả lập,
// không cần Docker, không khởi động container trong kiểm thử đơn vị.
test('CI chọn portal theo gói xa, giữ healthcheck cho dịch vụ được dựng', () => {
  const ci = read('.github/workflows/ci.yml')
  const start = ci.indexOf('      - name: Dựng lõi và portal tương ứng với các gói đã cài\n')
  assert.ok(start >= 0)
  const end = ci.indexOf('      - name:', start + 1)
  assert.ok(end > start)
  const step = ci.slice(start, end)
  assert.match(step, /INSTALLED_MODULES: \$\{\{ matrix\.modules \}\}/)
  const script = step
    .split('        run: |\n')[1]
    .split('\n')
    .map((line) => line.replace(/^          /, ''))
    .join('\n')
  const mock = `docker() { printf '%s\\n' "$@"; }
sh() { printf '%s\\n' "$@"; }
`
  for (const [modules, portals] of [
    ['quan-ly-thiet-bi', []],
    ['xa,quan-ly-thiet-bi', ['citizen', 'commune']],
  ]) {
    const result = spawnSync('sh', ['-ec', mock + script], {
      encoding: 'utf8',
      env: { ...process.env, INSTALLED_MODULES: modules },
    })
    assert.equal(result.status, 0, result.stderr)
    const args = result.stdout.trim().split('\n')
    assert.deepEqual(args, [
      'compose',
      'up',
      '-d',
      '--build',
      'db',
      'db-setup',
      'identity',
      'identity-setup',
      'rest-keys',
      'rest',
      'gateway',
      'api-docs',
      'workflow-engine',
      'orchestrator',
      'storage',
      'files',
      'accounts',
      'admin',
      ...portals,
      'core/tests/wait-ready.sh',
      '900',
    ])
  }
  assert.match(ci, /if: matrix\.modules == 'quan-ly-thiet-bi'/)
  assert.match(ci, /if: matrix\.modules == 'xa,quan-ly-thiet-bi'/)
})

const root = fileURLToPath(new URL('../../', import.meta.url))
const monitoringSecrets = ['GRAFANA_ADMIN_PASSWORD', 'MONITOR_DB_PASSWORD']
const iotSecrets = [
  'IOT_DB_PASSWORD',
  'IOT_SIM_DB_PASSWORD',
  'IOT_SIM_PASSWORD',
  'IOT_INGEST_PASSWORD',
  'IOT_ARCHIVE_ACCESS_KEY',
  'IOT_ARCHIVE_SECRET_KEY',
]
const extensionSecrets = [...monitoringSecrets, ...iotSecrets]
const fixture = read('.env.example')
  .replace(/^COMMUNEOS_ADMIN_PASSWORD=.*$/m, 'COMMUNEOS_ADMIN_PASSWORD=TestAccount123!')
  .replace(/^COMMUNEOS_MODULES=.*$/m, 'COMMUNEOS_MODULES=xa,quan-ly-thiet-bi')
const shellEnv = { ...process.env, COMPOSE_PROFILES: '', EXTRA_PROFILES: '', COMMUNEOS_MODULES: 'xa,quan-ly-thiet-bi' }
const shell = (script, args, env = {}) =>
  spawnSync('sh', [join(root, script), ...args], {
    cwd: root,
    env: { ...shellEnv, ...env },
    encoding: 'utf8',
  })
function withTemp(t, callback) {
  const dir = mkdtempSync(join(tmpdir(), 'communeos-ops-'))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  callback(dir)
}
function envWith(keys) {
  return extensionSecrets.reduce(
    (text, key) => text.replace(new RegExp(`^${key}=.*$`, 'm'), `${key}=${keys.includes(key) ? 'a'.repeat(48) : ''}`),
    fixture,
  )
}

test('check-env chỉ chặn bí mật theo profile đang dùng, cả trên localhost', (t) =>
  withTemp(t, (dir) => {
    const file = join(dir, '.env')
    const check = (keys, profile, extra = '', modules = 'xa,quan-ly-thiet-bi') => {
      writeFileSync(file, envWith(keys))
      return shell('core/ops/check-env.sh', [file], {
        COMPOSE_PROFILES: profile,
        EXTRA_PROFILES: extra,
        COMMUNEOS_MODULES: modules,
      })
    }
    assert.equal(check([], '').status, 0)
    assert.equal(check(monitoringSecrets, 'monitoring').status, 0)
    assert.equal(check(iotSecrets, 'iot').status, 0)
    assert.equal(check(extensionSecrets, 'monitoring,iot').status, 0)
    for (const key of extensionSecrets) {
      const profile = monitoringSecrets.includes(key) ? 'monitoring' : 'iot'
      const result = check(
        extensionSecrets.filter((k) => k !== key),
        '',
        profile,
      )
      assert.equal(result.status, 1, key)
      assert.ok(result.stdout.includes(key), key)
    }
    assert.equal(check(extensionSecrets, 'iot', '', 'xa').status, 1)
    writeFileSync(
      file,
      envWith(extensionSecrets).replace(/^GRAFANA_ADMIN_PASSWORD=.*$/m, 'GRAFANA_ADMIN_PASSWORD=short'),
    )
    assert.equal(shell('core/ops/check-env.sh', [file], { EXTRA_PROFILES: 'monitoring' }).status, 1)
    // Không cần biến môi trường export: profile trong .env cũng được nhận diện.
    writeFileSync(file, envWith([]) + '\nCOMPOSE_PROFILES=monitoring\n')
    const env = { ...shellEnv }
    delete env.COMPOSE_PROFILES
    const result = spawnSync('sh', [join(root, 'core/ops/check-env.sh'), file], { env, encoding: 'utf8' })
    assert.equal(result.status, 1)
    assert.match(result.stdout, /GRAFANA_ADMIN_PASSWORD/)
  }))

test('make check-env bỏ qua biến escape của container, giữ kiểm tra biến Compose bắt buộc', (t) =>
  withTemp(t, (dir) => {
    // Dùng đúng Makefile và tệp Compose như CI, không chỉ gọi check-env.sh.
    for (const file of [
      'Makefile',
      'docker-compose.yml',
      '.env.example',
      'core/ops/check-env.sh',
      'core/ops/secrets.sh',
      'core/identity/check-admin-env.sh',
    ]) {
      const dest = join(dir, file)
      mkdirSync(join(dest, '..'), { recursive: true })
      copyFileSync(join(root, file), dest)
    }
    writeFileSync(join(dir, 'docker'), '#!/bin/sh\nexit 0\n', { mode: 0o700 })
    const env = { ...shellEnv, PATH: `${dir}:${process.env.PATH}`, COMPOSE: 'docker compose' }
    delete env.COMPOSE_PROFILES
    delete env.COMMUNEOS_MODULES
    const make = (...args) => spawnSync('make', args, { cwd: dir, env, encoding: 'utf8' })
    const file = join(dir, '.env')
    writeFileSync(
      file,
      read('.env.example')
        .replace(/^#COMPOSE_PROFILES=https$/m, 'COMPOSE_PROFILES=https')
        .replace(/^COMMUNEOS_MODULES=.*$/m, 'COMMUNEOS_MODULES='),
    )
    assert.equal(make('secrets').status, 0)
    const configured = readFileSync(file, 'utf8')
    assert.doesNotMatch(configured, /^IOT_TENANT=/m)
    const coreOnly = make('check-env')
    assert.equal(coreOnly.status, 0, coreOnly.stdout + coreOnly.stderr)

    // Không cần IOT_TENANT khi bật iot: Compose có giá trị mặc định.
    const iot = configured.replace(/^COMMUNEOS_MODULES=.*$/m, 'COMMUNEOS_MODULES=quan-ly-thiet-bi')
    writeFileSync(file, iot)
    assert.equal(make('check-env', 'EXTRA_PROFILES=monitoring,iot').status, 0)
    // Bí mật mở rộng vẫn bắt buộc khi bật profile.
    writeFileSync(file, iot.replace(/^IOT_SIM_PASSWORD=.*$/m, 'IOT_SIM_PASSWORD='))
    const missingIot = make('check-env', 'EXTRA_PROFILES=iot')
    assert.equal(missingIot.status, 2)
    assert.match(missingIot.stdout, /IOT_SIM_PASSWORD/)
    // Biến nội suy thực sự của Compose vẫn bị chặn nếu thiếu.
    writeFileSync(file, configured.replace(/^POSTGRES_DB=.*$/m, 'POSTGRES_DB='))
    const missingCore = make('check-env')
    assert.equal(missingCore.status, 2)
    assert.match(missingCore.stdout, /POSTGRES_DB/)
  }))

test('make secrets sinh đủ tám bí mật, không thay giá trị mạnh và giữ quyền tệp', (t) =>
  withTemp(t, (dir) => {
    const file = join(dir, '.env')
    // Giả lập Compose và volume; không chạm Docker hay .env của người phát triển.
    writeFileSync(
      join(dir, 'docker'),
      `#!/bin/sh
case "$1 $2" in
  'compose config') printf 'name: communeos-test\n' ;;
  'volume ls') [ "\${TEST_INSTALLED:-0}" = 1 ] && printf 'communeos-test_db-data\n' ;;
esac
exit 0
`,
      { mode: 0o700 },
    )
    const env = { PATH: `${dir}:${process.env.PATH}`, COMPOSE: 'docker compose' }
    writeFileSync(file, envWith([monitoringSecrets[0]]))
    const first = shell('core/ops/secrets.sh', [file], env)
    assert.equal(first.status, 0, first.stderr)
    const output = readFileSync(file, 'utf8')
    for (const key of extensionSecrets) {
      assert.match(output, new RegExp(`^${key}=[a-f0-9]{48}$`, 'm'))
    }
    assert.match(output, new RegExp(`^${monitoringSecrets[0]}=${'a'.repeat(48)}$`, 'm'))
    assert.equal(statSync(file).mode & 0o777, 0o600)
    assert.equal(shell('core/ops/secrets.sh', [file], env).status, 0)
    assert.equal(readFileSync(file, 'utf8'), output)
    // Bản cài đã có dữ liệu: giữ bí mật đang dùng, nhưng bổ sung khóa mới còn thiếu.
    writeFileSync(
      file,
      output
        .replace(/^GRAFANA_ADMIN_PASSWORD=.*$/m, 'GRAFANA_ADMIN_PASSWORD=old-value')
        .replace(/^IOT_SIM_PASSWORD=.*$/m, 'IOT_SIM_PASSWORD='),
    )
    assert.equal(shell('core/ops/secrets.sh', [file], { ...env, TEST_INSTALLED: '1' }).status, 0)
    const upgraded = readFileSync(file, 'utf8')
    assert.match(upgraded, /^GRAFANA_ADMIN_PASSWORD=old-value$/m)
    assert.match(upgraded, /^IOT_SIM_PASSWORD=[a-f0-9]{48}$/m)
  }))

test('wait-ready bỏ qua orphan/profile tắt, nhưng không bỏ qua init lỗi', (t) =>
  withTemp(t, (dir) => {
    const mock = join(dir, 'compose')
    writeFileSync(
      mock,
      `#!/bin/sh
case "$1" in
  config) printf '%s\n' "$TEST_SERVICES" ;;
  ps) printf '%s\n' "$TEST_STATUS" ;;
  *) exit 1 ;;
esac
`,
      { mode: 0o700 },
    )
    const services = 'db\nmonitor-db-setup\niot-db-setup\nprometheus'
    const healthy =
      'db|running|healthy|0\nmonitor-db-setup|exited||0\niot-db-setup|exited||0\nprometheus|running|healthy|0'
    const check = (status, active = services) =>
      shell('core/tests/wait-ready.sh', ['0'], {
        COMPOSE: mock,
        TEST_SERVICES: active,
        TEST_STATUS: status,
      })
    assert.equal(check(healthy + '\nold-service|exited||1').status, 0)
    assert.equal(check(healthy.replace('iot-db-setup|exited||0', 'iot-db-setup|exited||1')).status, 1)
    assert.equal(check(healthy.replace('monitor-db-setup|exited||0', 'monitor-db-setup|created||0')).status, 1)
    assert.equal(check(healthy.replace('prometheus|running|healthy|0', 'prometheus|running|unhealthy|0')).status, 1)
    assert.equal(check('db|running|healthy|0\niot-worker|exited||0', 'db').status, 0)
    assert.equal(check('old-service|exited||0', 'db').status, 1)
  }))
