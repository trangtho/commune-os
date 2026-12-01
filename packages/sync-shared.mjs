// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { copyFileSync, mkdirSync } from 'node:fs'
import { resolve } from 'node:path'
const root = resolve(import.meta.dirname, '..')
for (const app of ['citizen', 'commune', 'admin']) {
  copyFileSync(
    resolve(root, 'packages/auth/cookie-policy.ts'),
    resolve(root, `apps/${app}/server/utils/cookie-policy.ts`),
  )
  copyFileSync(resolve(root, 'packages/auth/token-seal.ts'), resolve(root, `apps/${app}/server/utils/token-seal.ts`))
  if (app !== 'citizen')
    copyFileSync(
      resolve(root, 'packages/auth/portal-session.ts'),
      resolve(root, `apps/${app}/server/utils/portal-session.ts`),
    )
  copyFileSync(
    resolve(root, 'packages/ui/tokens.css'),
    resolve(root, `apps/${app}/${app === 'admin' ? 'app/assets/css' : 'assets/css'}/shared-tokens.css`),
  )
}
// Biểu đồ của Trung tâm điều hành (màn hình cán bộ, bảng quản trị).
for (const [utils, components] of [
  ['apps/commune/utils', 'apps/commune/components/ops'],
  ['apps/admin/app/utils', 'apps/admin/app/components/ops'],
]) {
  mkdirSync(resolve(root, components), { recursive: true })
  copyFileSync(resolve(root, 'packages/ui/ops-chart.ts'), resolve(root, `${utils}/ops-chart.ts`))
  for (const f of ['TrendChart.vue', 'BarList.vue'])
    copyFileSync(resolve(root, `packages/ui/${f}`), resolve(root, `${components}/${f}`))
}
console.log('Shared portal sources synchronized.')
