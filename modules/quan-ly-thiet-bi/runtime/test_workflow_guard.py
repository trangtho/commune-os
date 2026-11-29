# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Exercise the real shell guard with fake HTTP responses, without a live tenant."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parent.parent / 'test.sh'


class WorkflowGuardTest(unittest.TestCase):
    def run_guard(self, http, state):
        # Execute the actual helper functions and guard from test.sh.
        source = SCRIPT.read_text()
        helpers = source[source.index('ok()'):source.index('echo "Kiểm thử gói')]
        guard = source[source.index('# 5. Role checks'):source.index('r=$(call POST "$NV" "/workflow/$MOD/$ID/actions"')]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            curl = path / 'curl'
            curl.write_text('''#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
assert args[args.index('-X')+1] == 'POST'
payload = json.loads(args[args.index('-d')+1])
assert 'Authorization: Bearer leader-test' in args
if args[-1].endswith('/actions'):
    assert payload == {'action':'acknowledged'}
    status, code = '403', '42501'
else:
    assert args[-1].endswith('/rest/rpc/quan_ly_thiet_bi_item_status')
    assert payload == {'item_id':'QLTB-TEST-001','status':'acknowledged'}
    status, code = os.environ['TEST_HTTP'], os.environ['TEST_STATE']
    with open(os.environ['TEST_PAYLOAD'], 'w') as f:
        json.dump(payload, f)
print(json.dumps({'code':code,'message':'test response'})+'\\t'+status, end='')
''')
            curl.chmod(0o755)
            env = dict(os.environ, PATH=str(path)+os.pathsep+os.environ['PATH'],
                       TEST_HTTP=str(http), TEST_STATE=state, TEST_PAYLOAD=str(path/'payload.json'))
            shell = path/'guard.sh'
            shell.write_text('set -u\nGW=http://test.invalid\nMOD=quan-ly-thiet-bi\nID=QLTB-TEST-001\nLG=leader-test\nFAIL=0\n'+helpers+guard+'\nexit "$FAIL"\n')
            result = subprocess.run(['sh', str(shell)], env=env, text=True,
                                    capture_output=True, timeout=10)
            self.assertTrue((path/'payload.json').exists(), result.stderr)
            self.assertEqual(json.loads((path/'payload.json').read_text()),
                             {'item_id':'QLTB-TEST-001','status':'acknowledged'})
            return result

    def test_permission_denied(self):
        result = self.run_guard(403, '42501')
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertIn('ĐẠT', result.stdout)

    def test_bad_request_not_accepted(self):
        result = self.run_guard(400, 'PGRST102')
        self.assertEqual(result.returncode, 1)
        self.assertIn('direct 400 (SQLSTATE PGRST102)', result.stdout)

    def test_wrong_sqlstate_not_accepted(self):
        result = self.run_guard(403, 'PT403')
        self.assertEqual(result.returncode, 1)
        self.assertIn('SQLSTATE PT403', result.stdout)

    def test_successful_bypass_not_accepted(self):
        result = self.run_guard(200, '')
        self.assertEqual(result.returncode, 1)
        self.assertIn('direct 200', result.stdout)
