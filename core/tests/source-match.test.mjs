// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import test from 'node:test'
import assert from 'node:assert'
import './source-match.mjs'

test('source matching rejects non-matching strings in both assertion modes', () => {
  for (const target of [assert, assert.strict]) {
    target.match('abc', /abc/)
    target.throws(() => target.match('abc', /def/), { code: 'ERR_ASSERTION' })
    target.match('const n = (x) => x;', /const n=x=>x/)
    target.match('A=\nB=value\n', /^A=\s*$/m)
    target.throws(() => target.match('A=value\nB=\n', /^A=\s*$/m), { code: 'ERR_ASSERTION' })
    const re = /abc/g
    target.match('abc', re)
    target.match('abc', re)
    target.equal(re.lastIndex, 0)
  }
})
