// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'
import { sealToken, openToken } from '../../packages/auth/token-seal.ts'
import { securePortalCookie, portalOrigin, isSamePortalOrigin } from '../../packages/auth/cookie-policy.ts'
const root = resolve(import.meta.dirname, '../..')
const read = (p) => readFileSync(resolve(root, p), 'utf8')
const apps = ['citizen', 'commune', 'admin']
test('All portals build deterministically and expose readiness', () => {
  for (const app of apps) {
    assert.match(read(`apps/${app}/Dockerfile`), /npm ci/)
    assert.ok(existsSync(resolve(root, `apps/${app}/package-lock.json`)))
    const health = read(`apps/${app}/server/api/health.get.ts`)
    // Ứng dụng của gói xã kiểm tra bằng danh mục thủ tục; bảng quản trị (nền tảng) bằng hàm công khai của lõi.
    assert.match(health, app === 'admin' ? /public_platform/ : /procedure_catalog/)
    assert.match(health, /503/)
  }
})
test('Staff supplement follows workflow; no direct database utility', () => {
  assert.ok(!existsSync(resolve(root, 'apps/commune/server/utils/database.ts')))
  assert.match(
    read('apps/commune/server/api/applications/[id]/complete-supplement.post.ts'),
    /coreWorkflow.*'supplement'/,
  )
  assert.match(read('core/orchestrator/server.mjs'), /X-Workflow-Expected-Status/)
  assert.match(read('modules/xa/db/36-workflow-expected-status.sql'), /FOR UPDATE/)
  assert.match(read('modules/xa/db/36-workflow-expected-status.sql'), /x-workflow-expected-status/)
  assert.match(read('modules/xa/module.json'), /"db\/36-workflow-expected-status.sql"/)
  assert.ok(!JSON.parse(read('apps/commune/package.json')).dependencies.pg)
})
test('All copies of shared source are in sync', () => {
  for (const app of apps) {
    assert.equal(read(`apps/${app}/server/utils/token-seal.ts`), read('packages/auth/token-seal.ts'))
    const dir = app === 'admin' ? 'app/assets/css' : 'assets/css'
    assert.equal(read(`apps/${app}/${dir}/shared-tokens.css`), read('packages/ui/tokens.css'))
    assert.match(read(`apps/${app}/nuxt.config.ts`), /shared-tokens.css/)
  }
  for (const app of ['commune', 'admin'])
    assert.equal(read(`apps/${app}/server/utils/portal-session.ts`), read('packages/auth/portal-session.ts'))
  // Biểu đồ của Trung tâm điều hành: một bản gốc trong packages/ui (node packages/sync-shared.mjs để chép lại).
  for (const [utils, components] of [
    ['apps/commune/utils', 'apps/commune/components/ops'],
    ['apps/admin/app/utils', 'apps/admin/app/components/ops'],
  ]) {
    assert.equal(read(`${utils}/ops-chart.ts`), read('packages/ui/ops-chart.ts'))
    for (const f of ['TrendChart.vue', 'BarList.vue'])
      assert.equal(read(`${components}/${f}`), read(`packages/ui/${f}`), f)
  }
})
test('Operations dashboard reads numbers computed by the core, not raw records', () => {
  // Lõi tính số liệu (RLS theo đơn vị); ứng dụng chỉ hiển thị.
  const sql = read('core/db/init/12-dieu-hanh.sql')
  assert.match(sql, /FUNCTION api\.ops_summary\(p_days int/)
  assert.match(sql, /FUNCTION api\.ops_widgets\(\)/)
  assert.match(read('core/db/migrate.sh'), /workflow_registry_sync[\s\S]*stats_widgets_sync/)
  const server = read('apps/commune/server/api/dieu-hanh.get.ts')
  assert.match(server, /coreRpc<.+>\(event, 'ops_summary'/)
  assert.match(server, /'ops_widgets'/)
  const page = read('apps/commune/pages/bao-cao/index.vue')
  assert.match(page, /useFetch<.+>\('\/api\/dieu-hanh'/)
  assert.doesNotMatch(page, /\/api\/applications/)
  assert.match(page, /useAutoRefresh\(/)
  assert.match(read('apps/admin/app/pages/index.vue'), /\/rpc\/ops_summary/)
  for (const m of ['xa', 'doanh-nghiep']) assert.ok(JSON.parse(read(`modules/${m}/module.json`)).stats.length > 0, m)
})
test('Encrypted tokens roundtrip, cannot cross scopes or be tampered', () => {
  const secret = 'x'.repeat(32)
  const data = { t: 'fake-token', e: Date.now() + 60000 }
  const sealed = sealToken(secret, 'staff', data)
  assert.deepEqual(openToken(secret, 'staff', sealed), data)
  assert.equal(openToken(secret, 'admin', sealed), null)
  assert.equal(openToken('y'.repeat(32), 'staff', sealed), null)
  const raw = Buffer.from(sealed, 'base64url')
  raw[28] ^= 1
  assert.equal(openToken(secret, 'staff', raw.toString('base64url')), null)
  assert.throws(() => sealToken('short', 'staff', data))
})
test('Admin uses HttpOnly BFF instead of browser bearer tokens', () => {
  assert.doesNotMatch(read('apps/admin/app/composables/useAuth.ts'), /access_token|sessionStorage/)
  assert.match(read('apps/admin/app/composables/useApi.ts'), /\/api\/core/)
  assert.match(read('apps/admin/server/api/core/[...path].ts'), /adminSession.token/)
  assert.match(read('apps/admin/server/utils/portal-session.ts'), /httpOnly: true/)
  assert.match(read('apps/admin/server/utils/session.ts'), /sys_admin/)
  // receptionist là vai trò của gói xã (modules/xa/identity/realm.json); màn hình cán bộ xã vẫn nhận vai trò này.
  assert.match(read('apps/commune/server/utils/session.ts'), /receptionist/)
  assert.match(read('modules/xa/identity/realm.json'), /"receptionist"/)
})

test('HTTP cookies require explicit opt-in for loopback and RFC1918 IPv4', () => {
  for (const host of [
    'localhost',
    '127.0.0.1',
    '127.0.0.2',
    '[::1]',
    '10.0.0.1',
    '172.16.0.1',
    '172.31.255.254',
    '192.168.1.10',
  ]) {
    assert.equal(securePortalCookie(new URL(`http://${host}:3002`), true, ''), false)
    assert.equal(securePortalCookie(new URL(`http://${host}:3002`), false, ''), true)
    assert.equal(securePortalCookie(new URL(`https://${host}:3002`), true, ''), true)
  }
  for (const host of [
    'localhost.example.org',
    '192.168.1.10.example.org',
    '172.15.0.1',
    '172.32.0.1',
    '192.169.1.1',
    '8.8.8.8',
    '169.254.0.1',
    '100.64.0.1',
    '[fc00::1]',
    'example.org',
  ]) {
    assert.equal(securePortalCookie(new URL(`http://${host}`), true, ''), true)
  }
  for (const app of apps)
    assert.equal(read(`apps/${app}/server/utils/cookie-policy.ts`), read('packages/auth/cookie-policy.ts'))
})

test('Configured HTTPS origin works behind HTTP proxy and does not weaken Secure', () => {
  const upstream = new URL('http://127.0.0.1:3000/api/dang-nhap')
  const external = 'https://quantri.example.org:8443'
  assert.equal(portalOrigin(upstream, external + '/').origin, external)
  assert.equal(securePortalCookie(upstream, true, external), true)
  assert.equal(securePortalCookie(new URL('https://example.org'), true, 'http://192.168.1.10'), true)
  assert.equal(securePortalCookie(new URL('http://example.org'), true, 'http://192.168.1.10'), true)
  assert.equal(securePortalCookie(upstream, true, 'http://192.168.1.10:3001'), false)
  assert.equal(isSamePortalOrigin(upstream, external, 'same-origin', external), true)
  assert.equal(isSamePortalOrigin(upstream, upstream.origin, 'same-origin', external), false)
  assert.equal(isSamePortalOrigin(upstream, 'https://evil.example.org', 'same-origin', external), false)
  assert.equal(isSamePortalOrigin(upstream, external, 'cross-site', external), false)
  assert.equal(isSamePortalOrigin(upstream, external, 'same-site', external), false)
  assert.equal(isSamePortalOrigin(upstream, 'null', undefined, external), false)
  assert.equal(isSamePortalOrigin(upstream, undefined, undefined, external), true)
  for (const bad of [
    '*',
    'https://one.example.org,https://two.example.org',
    'https://user:pass@example.org',
    'https://example.org/path',
    'https://example.org?',
    'https://example.org#',
    'ftp://example.org',
  ]) {
    assert.throws(() => portalOrigin(upstream, bad))
  }
})

test('Direct LAN origin matches exactly and proxy headers are not trusted', () => {
  const lan = new URL('http://192.168.1.10:3001/api/dang-nhap')
  assert.equal(isSamePortalOrigin(lan, lan.origin, 'same-origin', ''), true)
  assert.equal(isSamePortalOrigin(lan, 'http://192.168.1.10:3002', undefined, ''), false)
  const compose = read('docker-compose.yml')
  for (const app of apps) {
    const name = app.toUpperCase()
    assert.ok(compose.includes('PORTAL_PUBLIC_ORIGIN: ${' + name + '_PORTAL_PUBLIC_ORIGIN:-}'))
    assert.ok(compose.includes('${PORTAL_BIND_ADDRESS:-127.0.0.1}:${' + name + '_PORT:-'))
  }
  for (const app of ['admin', 'commune']) {
    const middleware = read(`apps/${app}/server/middleware/same-origin.ts`)
    assert.match(middleware, /xForwardedHost: false, xForwardedProto: false/)
    assert.match(middleware, /isSamePortalOrigin\(url, origin, site\)/)
  }
  for (const p of [
    'packages/auth/portal-session.ts',
    'apps/citizen/server/utils/session.ts',
    'apps/citizen/server/utils/identity.ts',
    'apps/citizen/server/utils/counter-sessions.ts',
    'apps/citizen/server/utils/oidc.ts',
  ]) {
    assert.match(
      read(p),
      /securePortalCookie\(getRequestURL\(event, \{xForwardedHost: false, xForwardedProto: false\}\)\)/,
    )
  }
})
test('Core SQL knows nothing about the commune module (citizens, procedures, dossiers)', () => {
  // Lõi phải cài được khi không có gói xã: SQL của lõi không dùng bảng, hàm của gói xã (bỏ qua chú thích).
  const dir = resolve(root, 'core/db/init')
  for (const f of readdirSync(dir).filter((f) => f.endsWith('.sql'))) {
    const code = readFileSync(resolve(dir, f), 'utf8').replace(/--.*$/gm, '')
    assert.doesNotMatch(
      code,
      /\b(citizens|procedures|applications|application_events|set_dossier_status|dossier_count)\b/,
      f,
    )
    // Không cột, tham số, vai trò, giá trị mặc định mang khái niệm của gói xã (sổ ghi nhận dùng ref_id, không dossier_id).
    // Bỏ qua: kiểu regprocedure của PostgreSQL và dòng đổi tên cột dossier_id → ref_id cho bản cài cũ.
    const own = code
      .replace(/\bto_regprocedure\b|::regprocedure\b/g, '')
      .replace(/^.*(RENAME COLUMN dossier_id TO ref_id|column_name = 'dossier_id').*$/gm, '')
    assert.doesNotMatch(own, /dossier|citizen|procedure|receptionist|supervisor/i, f)
    // Thông báo lỗi, mô tả API của lõi nói "đơn vị", không nói "xã".
    assert.doesNotMatch(own, /(^|[^\p{L}])xã([^\p{L}]|$)/iu, f)
  }
  assert.doesNotMatch(
    read('core/orchestrator/server.mjs').replace(/\/\/.*$/gm, ''),
    /xu-ly-ho-so|set_dossier_status|CITIZEN_/,
  )
  for (const m of ['xa', 'doanh-nghiep']) {
    const manifest = JSON.parse(read(`modules/${m}/module.json`))
    assert.equal(manifest.name, m)
    for (const f of manifest.db) assert.ok(existsSync(resolve(root, `modules/${m}/${f}`)), `${m}/${f}`)
  }
})
test('Core services, gateway and realm know nothing about the commune module', () => {
  // Mã chạy được của lõi (bỏ chú thích) không được nhắc tên bảng, hàm, đường dẫn, client của gói xã: mọi thứ riêng của gói
  // nằm trong modules/<gói>/module.json.
  const XA = /citizen|dossier|procedure|handoff|staff[-_]document|xu-ly-ho-so|set_dossier_status/i
  const strip = (code, comment) =>
    code
      .split('\n')
      .filter((l) => !comment.test(l))
      .join('\n')
  const files = [
    ['core/orchestrator/server.mjs', /^\s*\/\//],
    ['core/files/server.mjs', /^\s*\/\//],
    ['core/accounts/server.mjs', /^\s*\/\//],
    ['core/ai/server.mjs', /^\s*\/\//],
    ['core/identity/setup.mjs', /^\s*\/\//],
    ['core/db/migrate.sh', /^\s*#/],
    ['core/gateway/apisix.yaml', /^\s*#/],
    ['core/backup/backup.sh', /^\s*#/],
  ]
  for (const [f, comment] of files) {
    let code = strip(read(f), comment)
    const hit = code.split('\n').find((l) => XA.test(l))
    assert.equal(hit, undefined, `${f}: ${hit}`)
  }
  // Lõi không lấy gói nào làm mặc định: không đặt COMMUNEOS_MODULES thì không có gói nào (chỉ lõi).
  for (const f of [
    'core/orchestrator/server.mjs',
    'core/files/server.mjs',
    'core/accounts/server.mjs',
    'core/ai/server.mjs',
    'core/identity/setup.mjs',
    'core/db/migrate.sh',
    'core/api-docs/50-communeos.sh',
  ]) {
    assert.doesNotMatch(read(f), /COMMUNEOS_MODULES\s*(\|\||\?\?)\s*['"][a-z]|COMMUNEOS_MODULES:-[a-z]/, f)
  }
  // Đặt COMMUNEOS_MODULES= (rỗng) trong .env thì docker compose không thay bằng gói mẫu (dùng "-", không dùng ":-").
  assert.doesNotMatch(read('docker-compose.yml'), /COMMUNEOS_MODULES:-/)
  // Realm Keycloak của lõi không có client, vai trò, thuộc tính của gói (gói xã: modules/xa/identity/realm.json).
  assert.doesNotMatch(read('core/identity/realm/communeos-realm.json'), /citizen|receptionist|supervisor/)
  const coreRoles = JSON.parse(read('core/identity/realm/communeos-realm.json'))
    .roles.realm.map((r) => r.name)
    .filter((r) => !['offline_access', 'uma_authorization', 'default-roles-communeos'].includes(r))
    .sort()
  assert.deepEqual(coreRoles, ['leader', 'officer', 'sys_admin'])
  // Đặc tả API của lõi không có đường dẫn riêng của gói (đặc tả của gói: modules/<gói>/api-docs.yaml).
  assert.doesNotMatch(
    read('core/api-docs/core-services.yaml'),
    /^  \/(workflow|files)\/(dossiers|documents|staff-documents|handoffs)|^  \/public\/rpc\/procedure/m,
  )
})

test('Bản sao bộ so khớp mã nguồn trong các ứng dụng giống hệt core/tests/source-match.mjs', () => {
  const source = readFileSync(resolve(root, 'core/tests/source-match.mjs'), 'utf8')
  for (const app of ['citizen', 'commune']) {
    assert.equal(readFileSync(resolve(root, `apps/${app}/tests/source-match.mjs`), 'utf8'), source, app)
  }
})
test('Dịch thuật, bản địa hóa là dịch vụ của lõi; bảng quản trị không giữ chữ của gói', () => {
  const sql = read('core/db/init/18-ban-dia-hoa.sql')
  assert.match(sql, /FUNCTION api\.i18n_bundle\(p_lang text/)
  assert.match(sql, /INSERT INTO core_public_rpc \(module, name\) VALUES \('core', 'i18n_bundle'\)/)
  assert.match(read('core/db/migrate.sh'), /i18n_sync[\s\S]*-> 'i18n'[\s\S]*DELETE FROM core_messages/)
  // Mọi gói có sẵn khai báo bản dịch; tệp nằm trong gói.
  for (const m of readdirSync(resolve(root, 'modules')).filter((d) =>
    existsSync(resolve(root, `modules/${d}/module.json`)),
  )) {
    const manifest = JSON.parse(read(`modules/${m}/module.json`))
    assert.ok(manifest.i18n?.en, `${m}: thiếu mục "i18n" tiếng Anh`)
    for (const f of Object.values(manifest.i18n)) assert.ok(existsSync(resolve(root, `modules/${m}/${f}`)), `${m}/${f}`)
  }
  // Bảng quản trị tra chữ của gói qua lõi (useCoreI18n), không có từ điển thao tác sổ, tên gói riêng.
  for (const f of ['vi.ts', 'en.ts']) assert.doesNotMatch(read(`apps/admin/app/locales/${f}`), /'ledger\.action\./)
  assert.match(read('apps/admin/app/composables/useCoreI18n.ts'), /\/rpc\/i18n_bundle/)
  for (const f of ['composables/useModules.ts', 'composables/useCatalogs.ts', 'pages/tac-tu.vue', 'pages/so-cai.vue'])
    assert.match(read(`apps/admin/app/${f}`), /useCoreI18n\(\)/, f)
})
