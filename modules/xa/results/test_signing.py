# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from pades import make_pdf, sign_pdf, verify_pdf
from service import publish_once, path_for, safe_token, RequestError


class SigningTests(unittest.TestCase):
    def test_token_and_path(self):
        self.assertTrue(safe_token('Bearer ' + 'a'*32, 'a'*32))
        self.assertFalse(safe_token('Bearer abc', 'abc'))
        self.assertFalse(safe_token('wrong', 'a'*32))
        with self.assertRaises(RequestError):
            path_for(Path('/tmp'), '../a')

    def test_immutable_publication(self):
        with tempfile.TemporaryDirectory() as d:
            p = path_for(Path(d), 'DEMO-1')
            publish_once(p, b'first')
            publish_once(p, b'second')
            self.assertEqual(p.read_bytes(), b'first')

    @unittest.skipUnless(importlib.util.find_spec('pyhanko') and importlib.util.find_spec('reportlab') and shutil.which('openssl'), 'Real PAdES dependencies unavailable')
    def test_signed_document_and_tamper(self):
        with tempfile.TemporaryDirectory() as d:
            keydir = Path(d) / 'keys'
            password = 'demo-test-only-strong'
            subprocess.run(['sh', str(Path(__file__).with_name('create-demo-keys.sh')), str(keydir)],
                           env={**os.environ, 'RESULTS_P12_PASSWORD': password}, check=True, capture_output=True)
            pdf = make_pdf({'id':'DEMO-1','tenant_code':'xa-demo','title':'Thủ tục mẫu','completed_at':'2026-12-05'})
            signed = sign_pdf(pdf, keydir/'signer.p12', password)
            self.assertTrue(verify_pdf(signed, keydir/'root.crt'))
            changed = bytearray(signed)
            changed[10] ^= 1
            self.assertFalse(verify_pdf(bytes(changed), keydir/'root.crt'))
