// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { DOCUMENT_ACCEPT, isSupportedHeicSize, prepareDocumentFile } from '../utils/document-file.ts'

test('Retain the original picker filter for iOS JPEG conversion', () => {
  assert.equal(DOCUMENT_ACCEPT, '.pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg')
})

test('24 MP iPhone photos in both orientations fit within the HEIC pixel budget', () => {
  assert.equal(isSupportedHeicSize(5712, 4284), true)
  assert.equal(isSupportedHeicSize(4284, 5712), true)
  assert.equal(isSupportedHeicSize(5000, 5000), true)
  assert.equal(isSupportedHeicSize(5001, 5000), false)
  assert.equal(isSupportedHeicSize(8064, 6048), false)
  assert.equal(isSupportedHeicSize(0, 4284), false)
  assert.equal(isSupportedHeicSize(NaN, 4284), false)
})

test('JPEG delivered by the platform picker remains unchanged', async () => {
  const file = new File(['fixture'], 'photo.jpg', { type: 'image/jpeg' })
  assert.equal(await prepareDocumentFile(file), file)
})

test('A decoded 24 MP HEIC reaches the JPEG conversion step', async (t) => {
  const saved = Object.getOwnPropertyDescriptors(globalThis)
  const canvas = {
    width: 0,
    height: 0,
    getContext: () => ({ fillStyle: '', fillRect() {}, drawImage() {} }),
    toBlob: (callback) => callback(new Blob(['jpeg fixture'], { type: 'image/jpeg' })),
  }
  t.after(() => {
    for (const key of ['window', 'document', 'Image']) {
      if (saved[key]) Object.defineProperty(globalThis, key, saved[key])
      else delete globalThis[key]
    }
  })
  globalThis.window = { confirm: () => true, setTimeout, clearTimeout }
  globalThis.document = { createElement: () => canvas }
  globalThis.Image = class {
    naturalWidth = 5712
    naturalHeight = 4284
    set src(_url) {
      queueMicrotask(() => this.onload())
    }
  }
  const original = new File(['heic fixture'], 'photo.heic', { type: 'image/heic' })
  const result = await prepareDocumentFile(original)
  assert.equal(result.type, 'image/jpeg')
  assert.equal(result.name, 'photo.jpg')
  assert.equal(canvas.width, 5712)
  assert.equal(canvas.height, 4284)
})
