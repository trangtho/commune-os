// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Bộ công cụ viết gói (core/sdk/module-sdk.mjs): gói có sẵn qua kiểm tra; khung vừa sinh qua kiểm tra; module.json sai
// bị bắt đúng chỗ. Chạy: make test-sdk (Node 22, không cần dựng hệ thống).
import test from 'node:test'
import assert from 'node:assert/strict'
import { cpSync, mkdtempSync, readFileSync, writeFileSync, rmSync, existsSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { tmpdir } from 'node:os'
import { validateModule, validateAll, createModule, i18nKeys } from '../sdk/module-sdk.mjs'

const MODULES = resolve(import.meta.dirname, '../../modules')
const tmp = () => mkdtempSync(join(tmpdir(), 'communeos-sdk-'))
const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'))
const writeJson = (p, v) => writeFileSync(p, JSON.stringify(v, null, 2))

// Chép gói doanh nghiệp sang thư mục tạm rồi sửa module.json, trả lỗi kiểm tra.
function broken(mutate, name = 'doanh-nghiep') {
  const dir = tmp()
  cpSync(join(MODULES, 'doanh-nghiep'), join(dir, name), { recursive: true })
  const file = join(dir, name, 'module.json')
  const m = readJson(file)
  m.name = name
  mutate(m, join(dir, name))
  writeJson(file, m)
  const { errors } = validateModule(dir, name)
  rmSync(dir, { recursive: true, force: true })
  return errors.join('\n')
}

test('Các gói có sẵn qua kiểm tra, không trùng tên giữa các gói', () => {
  const { targets, results, cross } = validateAll(MODULES)
  assert.ok(targets.includes('xa') && targets.includes('doanh-nghiep'))
  for (const name of targets) assert.deepEqual(results.get(name).errors, [], name)
  assert.deepEqual(cross, [])
})

test('Khung gói vừa sinh qua kiểm tra, đủ tệp, không trùng với gói có sẵn', () => {
  const dir = tmp()
  cpSync(MODULES, dir, { recursive: true })
  const { files } = createModule(dir, 'mua-sam', 'Đề nghị mua sắm')
  for (const f of [
    'module.json',
    'db/01-mua-sam.sql',
    'bpmn/mua-sam.bpmn20.xml',
    'kb/huong-dan.md',
    'i18n/en.json',
    'test.sh',
    'demo.sh',
    'README.md',
  ]) {
    assert.ok(files.includes(f) && existsSync(join(dir, 'mua-sam', f)), f)
  }
  // Windows không hỗ trợ kiểm tra quyền thực thi POSIX như Linux và macOS.
  if (process.platform !== 'win32') {
    assert.ok(statSync(join(dir, 'mua-sam', 'test.sh')).mode & 0o100, 'test.sh chạy được')
    assert.ok(statSync(join(dir, 'mua-sam', 'demo.sh')).mode & 0o100, 'demo.sh chạy được')
  }
  // demo.sh tạo đơn vị bằng công cụ chung của lõi, không gọi thẳng cơ sở dữ liệu.
  assert.match(readFileSync(join(dir, 'mua-sam', 'demo.sh'), 'utf8'), /core\/sdk\/demo-tenant\.sh mua-sam mua-sam-thu /)
  const { results, cross } = validateAll(dir)
  assert.deepEqual(results.get('mua-sam').errors, [])
  assert.deepEqual(cross, [])
  const sql = readFileSync(join(dir, 'mua-sam', 'db/01-mua-sam.sql'), 'utf8')
  // Chỉ dùng phần dùng chung của lõi, không chạm bảng của gói khác.
  assert.match(sql, /ENABLE ROW LEVEL SECURITY/)
  assert.match(sql, /public\.require_module\('mua-sam'\)/)
  assert.match(sql, /public\.is_workflow_call\(\)/)
  assert.match(sql, /public\.ledger_record\(/)
  assert.doesNotMatch(sql, /\b(citizens|dossiers|procedures|nghi_phep)\b/)
  rmSync(dir, { recursive: true, force: true })
})

test('Khung gói có danh mục mẫu; KIND thì gói định nghĩa loại đơn vị riêng', () => {
  const dir = tmp()
  cpSync(MODULES, dir, { recursive: true })
  createModule(dir, 'truong-hoc', 'Quản lý trường học', 'Trường học')
  createModule(dir, 'dung-chung', 'Dùng chung')
  const a = readJson(join(dir, 'truong-hoc', 'module.json'))
  const b = readJson(join(dir, 'dung-chung', 'module.json'))
  assert.deepEqual(a.tenantKind, { code: 'truong-hoc', title: 'Trường học' })
  assert.equal(b.tenantKind, undefined, 'không KIND: gói dùng cho mọi loại đơn vị')
  assert.equal(a.catalogs[0].name, 'loai-de-nghi')
  assert.equal(a.catalogs[0].view, 'truong_hoc_types')
  const { results, cross } = validateAll(dir)
  assert.deepEqual(results.get('truong-hoc').errors, [])
  assert.deepEqual(results.get('dung-chung').errors, [])
  assert.deepEqual(cross, [])
  rmSync(dir, { recursive: true, force: true })
})

test('Không sinh gói trùng thư mục, tên sai, tên dành cho lõi', () => {
  const dir = tmp()
  createModule(dir, 'thiet-bi', 'Thiết bị')
  assert.throws(() => createModule(dir, 'thiet-bi'), /không ghi đè/)
  for (const bad of ['Thiet-Bi', 'thiet_bi', '1abc', 'a', '../x', 'core'])
    assert.throws(() => createModule(dir, bad), bad)
  rmSync(dir, { recursive: true, force: true })
})

test('module.json sai bị bắt đúng chỗ', () => {
  assert.match(
    broken((m) => {
      m.workflow = []
    }),
    /mục "workflow" không có trong hợp đồng/,
  )
  assert.match(
    broken((m) => {
      m.name = 'khac'
    }),
    /"name" phải trùng tên thư mục/,
  )
  assert.match(
    broken((m) => {
      m.version = 'v1'
    }),
    /"version"/,
  )
  assert.match(
    broken((m) => {
      m.db.push('db/khong-co.sql')
    }),
    /không có tệp db\/khong-co\.sql/,
  )
  assert.match(
    broken((m) => {
      m.db.push('../xa/db/01-schema.sql')
    }),
    /không hợp lệ/,
  )
  assert.match(
    broken((m) => {
      m.workflows[0].statusRpc = 'ham_khong_co'
    }),
    /không tạo hàm api\.ham_khong_co/,
  )
  // Hồ dữ liệu (mục "lake"): bảng ảo lake.<view> phải có trong SQL của gói; tên tập đúng quy ước.
  assert.match(
    broken((m) => {
      m.lake = [{ name: 'don_nghi', title: 'Đơn nghỉ', view: 'khong_co' }]
    }),
    /không tạo bảng ảo lake\.khong_co/,
  )
  assert.match(
    broken((m) => {
      m.lake = [{ name: 'Sai-Ten', title: 'x', view: 'v' }]
    }),
    /"lake": tên tập dữ liệu "Sai-Ten" không hợp lệ/,
  )
  assert.match(
    broken((m) => {
      m.workflows[0].view = 'bang_khong_co'
    }),
    /không tạo bảng ảo api\.bang_khong_co/,
  )
  assert.match(
    broken((m) => {
      m.workflows[0].processKey = 'quy-trinh-khac'
    }),
    /<process id="quy-trinh-khac">/,
  )
  assert.match(
    broken((m) => {
      m.workflows[0].final = ['approved', 'huy']
    }),
    /thiếu <endEvent id="huy">/,
  )
  assert.match(
    broken((m) => {
      m.workflows[0].final = []
    }),
    /"final"/,
  )
  assert.match(
    broken((m) => {
      m.roles.push({ name: 'Truong Phong' })
    }),
    /tên vai trò "Truong Phong" không hợp lệ/,
  )
  assert.match(
    broken((m) => {
      m.roles.push({ ...m.roles[0] })
    }),
    /khai báo hai lần/,
  )
  assert.match(
    broken((m) => {
      m.knowledge[0].audience = 'citizen'
    }),
    /audience/,
  )
  assert.match(
    broken((m) => {
      m.attachments[0].view = 'khong_co'
    }),
    /api\.khong_co/,
  )
  assert.match(
    broken((m) => {
      m.publicRpc = ['drop table']
    }),
    /"publicRpc": tên hàm/,
  )
  assert.match(
    broken((m) => {
      m.publicRpc = ['leave_request_create', 'ham_khong_co']
    }),
    /api\.ham_khong_co/,
  )
  assert.match(
    broken((m) => {
      m.jobs = [{ name: 'x', rpc: 'leave_request_create', everyMinutes: 0, enabledBy: 'X' }]
    }),
    /"jobs"/,
  )
  assert.match(
    broken((m) => {
      m.files = [{ method: 'DELETE', path: 'x', rpc: 'leave_request_create' }]
    }),
    /"files": khai báo sai/,
  )
  assert.match(
    broken((m) => {
      m.knowledgeProvider = { search: 'a' }
    }),
    /đủ 4 hàm/,
  )
  assert.match(
    broken((m) => {
      m.stats = [{ rpc: 'ham_khong_co', title: 'X' }]
    }),
    /"stats" ham_khong_co: SQL của gói không tạo hàm/,
  )
  assert.match(
    broken((m) => {
      m.stats = [{ rpc: 'leave_stats_days_by_month' }]
    }),
    /"title" bắt buộc/,
  )
  assert.match(
    broken((m) => {
      m.stats = [{ rpc: 'leave_stats_days_by_month', title: 'X', chart: 'pie' }]
    }),
    /"chart"/,
  )
  assert.match(
    broken((m) => {
      m.stats = [m.stats[0], m.stats[0]]
    }),
    /khai báo hai lần/,
  )
  assert.match(
    broken((m, root) => {
      m.identity = 'identity/realm.json'
      cpSync(join(MODULES, 'xa/identity/realm.json'), join(root, 'identity/realm.json'))
      const f = readJson(join(root, 'identity/realm.json'))
      f.roles.realm.push({ name: 'leader' })
      f.users = []
      writeJson(join(root, 'identity/realm.json'), f)
    }),
    /vai trò của lõi "leader"[\s\S]*mục "users"|mục "users"[\s\S]*vai trò của lõi "leader"/,
  )
  assert.match(
    broken((m, root) => {
      writeFileSync(join(root, 'db/nghi-phep.sql'), 'CREATE VIEW api.leave_requests AS SELECT 1;')
    }),
    /thiếu dòng SPDX/,
  )
})

test('Hai gói khai báo trùng loại đối tượng, hàm công khai bị bắt', () => {
  const dir = tmp()
  cpSync(join(MODULES, 'doanh-nghiep'), join(dir, 'doanh-nghiep'), { recursive: true })
  cpSync(join(MODULES, 'doanh-nghiep'), join(dir, 'ban-sao'), { recursive: true })
  const m = readJson(join(dir, 'ban-sao/module.json'))
  m.name = 'ban-sao'
  writeJson(join(dir, 'ban-sao/module.json'), m)
  const { cross } = validateAll(dir)
  assert.ok(
    cross.some((e) => /Loại đối tượng \/workflow "leave-requests"/.test(e)),
    cross.join('\n'),
  )
  assert.ok(
    cross.some((e) => /Loại đính kèm \/files "leave-requests"/.test(e)),
    cross.join('\n'),
  )
  rmSync(dir, { recursive: true, force: true })
})

test('Bản dịch (mục "i18n"): gói có sẵn dịch đủ tiếng Anh; khung sinh sẵn bản dịch; khóa sai, tệp sai bị bắt', () => {
  // Gói có sẵn: đủ mọi khóa suy từ module.json, không có lưu ý thiếu bản dịch.
  for (const name of ['xa', 'doanh-nghiep', 'quan-ly-thiet-bi']) {
    const { errors, warnings } = validateModule(MODULES, name)
    assert.deepEqual(errors, [], name)
    assert.deepEqual(
      warnings.filter((w) => /i18n|bản dịch/.test(w)),
      [],
      name,
    )
  }
  const keys = i18nKeys(readJson(join(MODULES, 'doanh-nghiep', 'module.json')))
  assert.equal(keys.get('catalogs.loai-don.fields.max_days.label'), 'Số ngày tối đa')
  assert.ok(keys.has('agents.uu-tien-don-sap-nghi.title') && keys.has('tenantKind.title'))

  // Khung vừa sinh: tệp tiếng Anh có đủ khóa.
  const dir = tmp()
  createModule(dir, 'mua-sam', 'Đề nghị mua sắm')
  const r = validateModule(dir, 'mua-sam')
  assert.deepEqual(r.errors, [])
  assert.deepEqual(
    r.warnings.filter((w) => /i18n/.test(w)),
    [],
  )
  assert.equal(readJson(join(dir, 'mua-sam', 'i18n', 'en.json'))['catalogs.loai-de-nghi.title'], 'Request types')
  rmSync(dir, { recursive: true, force: true })

  assert.match(
    broken((m) => delete m.i18n),
    /^$/,
  )
  assert.match(
    broken((m) => (m.i18n = ['en'])),
    /"i18n" phải là/,
  )
  assert.match(
    broken((m) => (m.i18n = { english: 'i18n/en.json' })),
    /mã ngôn ngữ "english"/,
  )
  assert.match(
    broken((m) => (m.i18n = { en: 'i18n/khong-co.json' })),
    /không có tệp i18n\/khong-co.json/,
  )
  assert.match(
    broken((m, root) => writeJson(join(root, 'i18n', 'en.json'), { 'catalogs.loai-donn.title': 'Typo' })),
    /khóa "catalogs.loai-donn.title" không khớp/,
  )
  assert.match(
    broken((m, root) => writeJson(join(root, 'i18n', 'en.json'), { title: '' })),
    /giá trị của "title"/,
  )
  // Thiếu khóa chỉ là lưu ý (giao diện hiện chữ gốc), không chặn cài gói.
  const d2 = tmp()
  cpSync(join(MODULES, 'doanh-nghiep'), join(d2, 'doanh-nghiep'), { recursive: true })
  writeJson(join(d2, 'doanh-nghiep', 'i18n', 'en.json'), { title: 'Enterprise example' })
  const partial = validateModule(d2, 'doanh-nghiep')
  assert.deepEqual(partial.errors, [])
  assert.ok(partial.warnings.some((w) => /"i18n" en: thiếu \d+ khóa/.test(w)))
  rmSync(d2, { recursive: true, force: true })
})
