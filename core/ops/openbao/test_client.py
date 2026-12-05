# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock
from client import Bao, stage, validate_address, validate_values

DATA = {'CITIZEN_RESULTS_TOKEN': 'a'*64, 'RESULTS_P12_PASSWORD': 'b'*32}


class ClientTests(unittest.TestCase):
    def test_https_origin_only(self):
        self.assertEqual(validate_address('https://bao.example/'), 'https://bao.example')
        for address in ('http://bao.example', 'https://user@bao.example', 'https://bao.example/path'):
            with self.assertRaises(ValueError):
                validate_address(address)

    def test_safe_overlay(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / '.env.results'
            stage(target, DATA)
            self.assertIn('CITIZEN_RESULTS_TOKEN=' + DATA['CITIZEN_RESULTS_TOKEN'], target.read_text())
            if os.name != 'nt':
                self.assertEqual(target.stat().st_mode & 0o777, 0o600)
            for path in ('.env', '.env.example', 'secrets.txt'):
                with self.assertRaises(ValueError):
                    stage(Path(d) / path, DATA)
            with self.assertRaises(ValueError):
                validate_values({**DATA, 'RESULTS_P12_PASSWORD': 'bad\nINJECT=true'})

    def test_rotation_cas(self):
        b = Bao('https://bao.example')
        b.read = Mock(return_value=(dict(DATA), 5))
        b.request = Mock(return_value={'data': {'version': 6}})
        new, version = b.rotate()
        self.assertEqual(version, 6)
        self.assertNotEqual(new['CITIZEN_RESULTS_TOKEN'], DATA['CITIZEN_RESULTS_TOKEN'])
        self.assertEqual(new['RESULTS_P12_PASSWORD'], DATA['RESULTS_P12_PASSWORD'])
        self.assertEqual(b.request.call_args.args[1]['options'], {'cas': 5})
