// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert/strict'
import { isHeic, prepareDocumentFile } from '../utils/document-file.ts'

test('Standard PDF, PNG and JPEG inputs are preserved without conversion', async () => {
  for (const type of ['application/pdf', 'image/png', 'image/jpeg']) {
    const file = new File(['test'], 'fixture', { type })
    assert.equal(await prepareDocumentFile(file), file)
  }
})
test('HEIC MIME and unknown MIME with HEIF extension are detected, other types are not accepted', async () => {
  assert.equal(isHeic(new File(['a'], 'test.heic', { type: 'image/heic' })), true)
  assert.equal(isHeic(new File(['a'], 'test.HEIF')), true)
  assert.equal(isHeic(new File(['a'], 'test.heic', { type: 'text/html' })), false)
  await assert.rejects(prepareDocumentFile(new File(['a'], 'test.heic', { type: 'text/html' })))
  await assert.rejects(prepareDocumentFile(new File(['a'], 'test.HEIC')), /JPEG/)
})
test('Empty and oversized uploads are rejected before decoding', async () => {
  await assert.rejects(prepareDocumentFile(new File([], 'empty.jpg', { type: 'image/jpeg' })))
  await assert.rejects(
    prepareDocumentFile(new File([new Uint8Array(5 * 1024 * 1024 + 1)], 'large.heic', { type: 'image/heic' })),
    /5 MB/,
  )
})
