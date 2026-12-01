// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { demoLoginHint } from '../utils/demo-login-hint'

export default defineEventHandler((event) => {
  setHeader(event, 'Cache-Control', 'no-store, private')
  return demoLoginHint(process.env, getRequestHeaders(event))
})
