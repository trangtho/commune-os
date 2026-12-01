// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0

// Chỉ dành cho môi trường trình diễn cách ly trên máy phát triển. Không dùng bí mật thật.
export function demoLoginHint(
  env: Record<string, string | undefined>,
  headers: Record<string, string | string[] | undefined>,
) {
  if (env.DEMO_MODE !== 'true' || env.ADMIN_DEMO_HINT_ENABLED !== 'true') return null
  if (env.PORTAL_BIND_ADDRESS !== '127.0.0.1') return null
  if (!['localhost', '127.0.0.1'].includes(env.COMMUNEOS_DOMAIN || '')) return null
  if (env.PORTAL_PUBLIC_ORIGIN || env.COMPOSE_PROFILES) return null
  const host = headers.host
  if (typeof host !== 'string' || !/^(localhost|127\.0\.0\.1)(:\d{1,5})?$/i.test(host)) return null
  if (Object.keys(headers).some((name) => /^(forwarded$|x-forwarded-|via$|x-real-ip$)/i.test(name))) return null
  const username = env.ADMIN_DEMO_HINT_USERNAME?.trim()
  const password = env.ADMIN_DEMO_HINT_PASSWORD
  if (!username || !password) return null
  return { username, password }
}
