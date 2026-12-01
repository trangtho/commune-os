// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Cập nhật trực tiếp cho màn hình cán bộ (Server-Sent Events, plugins/live-updates.client.ts).
// Màn hình cán bộ không nối thẳng cơ sở dữ liệu (mọi dữ liệu qua cổng API của lõi), nên máy chủ này hỏi lõi mỗi 5 giây
// hai "dấu hiệu thay đổi" rất nhẹ, bằng token của cán bộ (RLS chỉ cho thấy dữ liệu của đơn vị mình):
//   * dòng mới nhất của sổ ghi nhận: mọi bước của mọi hồ sơ, đối tượng đều ghi sổ → sự kiện "applications";
//   * thông báo mới nhất cho cán bộ → sự kiện "notifications".
// Khi dấu hiệu đổi, gửi { resource } (không kèm mã hồ sơ hay dữ liệu cá nhân); trình duyệt tự tải lại dữ liệu đang xem.
// Luồng tự đóng trước khi token hết hạn; EventSource tự nối lại, lúc đó phiên được làm mới như mọi yêu cầu khác.
import { createEventStream, setHeader } from 'h3'
import { readSession } from '../utils/session'
import { claims } from '../utils/portal-session'

const POLL_MS = 5_000
const HEARTBEAT_MS = 25_000
const MAX_STREAM_MS = 10 * 60_000
const SOURCES = [
  { resource: 'applications', path: '/ledger?select=seq&order=seq.desc&limit=1' },
  { resource: 'notifications', path: '/staff_notifications?select=id,created_at&order=created_at.desc&limit=1' },
] as const

class Expired extends Error {}

export default defineEventHandler(async (event) => {
  const staff = await readSession(event)
  if (!staff) throw createError({ statusCode: 401, statusMessage: 'Phiên đăng nhập đã hết, vui lòng đăng nhập lại' })
  const { gatewayUrl } = useRuntimeConfig(event)
  setHeader(event, 'Cache-Control', 'no-cache, no-transform')
  setHeader(event, 'X-Accel-Buffering', 'no')
  const stream = createEventStream(event)

  let closed = false
  const push = (name: string, data: object) => {
    if (!closed) void stream.push({ event: name, data: JSON.stringify(data) }).catch(() => undefined)
  }
  async function marker(path: string): Promise<string> {
    const res = await fetch(`${gatewayUrl}/rest${path}`, {
      headers: { Authorization: `Bearer ${staff!.token}` },
      redirect: 'error',
      signal: AbortSignal.timeout(4_000),
    })
    if (res.status === 401) throw new Expired()
    if (!res.ok) throw new Error(`HTTP ${res.status}`)
    const rows = (await res.json()) as unknown[]
    return Array.isArray(rows) && rows.length ? JSON.stringify(rows[0]) : ''
  }

  const last = new Map<string, string>()
  let online = true
  let busy = false
  async function poll(initial = false) {
    if (busy || closed) return
    busy = true
    try {
      const results = await Promise.allSettled(SOURCES.map((s) => marker(s.path)))
      if (results.some((r) => r.status === 'rejected' && r.reason instanceof Expired)) return stop()
      const reachable = results.some((r) => r.status === 'fulfilled')
      if (!initial && reachable !== online) push('status', { status: reachable ? 'online' : 'offline' })
      online = reachable
      results.forEach((r, i) => {
        if (r.status !== 'fulfilled') return
        const { resource } = SOURCES[i]
        if (!initial && last.has(resource) && last.get(resource) !== r.value) push('change', { resource })
        last.set(resource, r.value)
      })
    } finally {
      busy = false
    }
  }

  const timers: ReturnType<typeof setInterval>[] = []
  let deadline: ReturnType<typeof setTimeout> | undefined
  const clear = () => {
    timers.forEach((t) => clearInterval(t))
    if (deadline) clearTimeout(deadline)
  }
  function stop() {
    if (closed) return
    closed = true
    clear()
    void stream.close().catch(() => undefined)
  }
  stream.onClosed(() => {
    closed = true
    clear()
  })

  await poll(true)
  push('status', { status: online ? 'online' : 'offline' })
  timers.push(setInterval(() => void poll(), POLL_MS))
  timers.push(setInterval(() => push('heartbeat', { t: Date.now() }), HEARTBEAT_MS))
  const exp = Number(claims(staff.token).exp) * 1000
  const lifetime = Number.isFinite(exp) ? Math.min(MAX_STREAM_MS, exp - Date.now() - 30_000) : MAX_STREAM_MS
  deadline = setTimeout(stop, Math.max(POLL_MS, lifetime))
  return stream.send()
})
