// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { configOidc } from '../../utils/oidc'
export default defineEventHandler(() => {
  const oidc = configOidc()
  return {
    password: true,
    demo: String(useRuntimeConfig().public.demoMode) === 'true',
    oidc: oidc.configured,
    vneid: oidc.vneid,
    verifiedFacts: oidc.verifiedFacts,
  }
})
