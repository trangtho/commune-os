// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Dịch vụ nhận dạng chữ (OCR) của lõi, không gian Trí tuệ số [I]. Chạy Tesseract trên chính máy chủ, trong mạng
// ai-internal: giấy tờ là dữ liệu mật nên không gửi ra dịch vụ bên ngoài. Ứng dụng gọi qua cổng: POST /ai/ocr
// (ai-gateway kiểm token rồi chuyển vào đây); dịch vụ này không mở cổng ra ngoài.
//
// POST /ocr   thân là ảnh PNG hoặc JPEG (tối đa 5 MB, Content-Type image/png | image/jpeg)
//   → { text, lines: [{ text, confidence }], confidence, ms }   confidence từ 0 đến 1 (trung bình theo từ)
// GET  /health
// Ảnh chỉ nằm trong thư mục tạm tới khi nhận dạng xong rồi bị xóa; không ghi log nội dung.
// Không dùng thư viện ngoài: chỉ Node.js 22 và chương trình tesseract.
import { createServer } from 'node:http'
import { spawn } from 'node:child_process'
import { mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const PORT = Number(process.env.PORT || 3000)
const LANGS = process.env.OCR_LANGS || 'vie+eng'
const MAX_BYTES = 5 * 1024 * 1024
const PSM = ['3', '6', '11'].includes(process.env.OCR_PSM) ? process.env.OCR_PSM : '3'
const TIMEOUT_MS = Number(process.env.OCR_TIMEOUT_MS || 30000)
const MAX_PARALLEL = Number(process.env.OCR_MAX_PARALLEL || 2)
let running = 0

class HttpError extends Error {
  constructor(status, message) {
    super(message)
    this.status = status
  }
}

const SIGNATURES = {
  'image/png': (b) => b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
  'image/jpeg': (b) => b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff,
}

async function readBody(req) {
  const chunks = []
  let size = 0
  for await (const c of req) {
    size += c.length
    if (size > MAX_BYTES) throw new HttpError(413, 'Ảnh vượt quá 5 MB')
    chunks.push(c)
  }
  return Buffer.concat(chunks)
}

// Chạy tesseract, đầu ra TSV: mỗi từ một dòng kèm độ tin cậy và vị trí (khối, đoạn, dòng).
function tesseract(file) {
  return new Promise((resolve, reject) => {
    const p = spawn('tesseract', [file, 'stdout', '-l', LANGS, '--psm', PSM, 'tsv'], {
      stdio: ['ignore', 'pipe', 'pipe'],
    })
    const out = []
    const timer = setTimeout(() => {
      p.kill('SIGKILL')
      reject(new HttpError(504, 'Nhận dạng quá lâu'))
    }, TIMEOUT_MS)
    p.stdout.on('data', (c) => out.push(c))
    p.on('error', (e) => {
      clearTimeout(timer)
      reject(e)
    })
    p.on('close', (code) => {
      clearTimeout(timer)
      if (code !== 0) reject(new HttpError(422, 'Không đọc được ảnh'))
      else resolve(Buffer.concat(out).toString('utf8'))
    })
  })
}

// Gộp các từ (level 5) theo dòng; độ tin cậy của dòng là trung bình độ tin cậy các từ.
export function parseTsv(tsv, includeBoxes = false) {
  const lines = new Map()
  for (const row of tsv.split('\n').slice(1)) {
    const c = row.split('\t')
    if (c.length < 12 || c[0] !== '5') continue
    const word = c[11].trim()
    const conf = Number(c[10])
    if (!word || !(conf >= 0)) continue
    const key = `${c[2]}.${c[3]}.${c[4]}`
    const line = lines.get(key) || { words: [], conf: [], boxes: [] }
    const [x, y, width, height] = c.slice(6, 10).map(Number)
    if ([x, y, width, height].every(Number.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0)
      line.boxes.push({ x, y, width, height })
    line.words.push(word)
    line.conf.push(conf)
    lines.set(key, line)
  }
  const out = [...lines.values()].map((l) => ({
    text: l.words.join(' '),
    confidence: Math.round(l.conf.reduce((a, b) => a + b, 0) / l.conf.length) / 100,
    ...(includeBoxes && l.boxes.length ? { box: unionBox(l.boxes) } : {}),
  }))
  const all = [...lines.values()].flatMap((l) => l.conf)
  return {
    text: out.map((l) => l.text).join('\n'),
    lines: out,
    confidence: all.length ? Math.round(all.reduce((a, b) => a + b, 0) / all.length) / 100 : 0,
  }
}

function unionBox(boxes) {
  const x = Math.min(...boxes.map((b) => b.x))
  const y = Math.min(...boxes.map((b) => b.y))
  return {
    x,
    y,
    width: Math.max(...boxes.map((b) => b.x + b.width)) - x,
    height: Math.max(...boxes.map((b) => b.y + b.height)) - y,
  }
}

async function ocr(req) {
  const type = String(req.headers['content-type'] || '')
    .split(';')[0]
    .trim()
  if (!SIGNATURES[type]) throw new HttpError(415, 'Chỉ nhận ảnh PNG hoặc JPEG')
  const body = await readBody(req)
  if (!body.length || !SIGNATURES[type](body)) throw new HttpError(415, 'Nội dung không khớp định dạng ảnh')
  if (running >= MAX_PARALLEL) throw new HttpError(429, 'Dịch vụ nhận dạng đang bận, vui lòng thử lại sau ít giây')
  running += 1
  const dir = await mkdtemp(join(tmpdir(), 'ocr-'))
  const t = Date.now()
  try {
    const file = join(dir, type === 'image/png' ? 'anh.png' : 'anh.jpg')
    await writeFile(file, body, { mode: 0o600 })
    return { ...parseTsv(await tesseract(file), true), ms: Date.now() - t }
  } finally {
    running -= 1
    await rm(dir, { recursive: true, force: true })
  }
}

const json = (res, code, body) => {
  res.writeHead(code, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
  res.end(JSON.stringify(body))
}

// Chạy làm dịch vụ khi gọi trực tiếp (node server.mjs); kiểm thử chỉ nạp hàm parseTsv.
if (import.meta.url === pathToFileURL(process.argv[1] || '').href)
  createServer((req, res) => {
    const path = new URL(req.url, 'http://ocr').pathname
    const work =
      req.method === 'GET' && path === '/health'
        ? Promise.resolve({ ok: true, langs: LANGS })
        : req.method === 'POST' && path === '/ocr'
          ? ocr(req)
          : Promise.reject(new HttpError(404, 'Không có đường dẫn này'))
    work
      .then((body) => json(res, 200, body))
      .catch((e) => {
        const code = e instanceof HttpError ? e.status : 500
        if (code >= 500) console.error(`[ocr] ${e.message}`)
        if (!res.headersSent)
          json(res, code, { message: code >= 500 && code !== 504 ? 'Dịch vụ nhận dạng gặp lỗi' : e.message })
      })
  }).listen(PORT, () => console.log(`Dịch vụ OCR chạy ở cổng ${PORT} (ngôn ngữ: ${LANGS})`))
