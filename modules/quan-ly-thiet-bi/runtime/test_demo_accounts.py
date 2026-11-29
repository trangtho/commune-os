# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import unittest
from demo_accounts import Api, CODE, LEADER, STAFF, MOD, DemoError, provision

PASS = 'TestPassword123!'
UID = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'


class FakeApi:
    def __init__(self, tenant=True, leader=True, staff=True):
        self.tenant = tenant
        self.users = {u: PASS for u, yes in [(LEADER, leader), (STAFF, staff)] if yes}
        self.disabled = set()
        self.mods = set()
        self.calls = []
        self.installed = {MOD, 'xa'}
        self.first_status = 200

    def ready(self, wanted):
        if not set(wanted) <= self.installed:
            raise DemoError('missing module')

    def login(self, username, password, role, tenant=None):
        if username == 'admin':
            return ('admin-token', '') if password == 'admin-pass' else (None, 'invalid')
        return (username + '-token', '') if self.users.get(username) == password else (None, 'invalid')

    def create(self, username):
        self.users[username] = 'temporary'
        return {'username': username, 'temporaryPassword': 'temporary'}

    def request(self, method, path, token=None, data=None):
        self.calls.append((method, path))
        if path == '/accounts/first-password':
            if self.first_status == 200:
                self.users[data['username']] = data['newPassword']
            return self.first_status, {}
        raise AssertionError(path)

    def require(self, method, path, token=None, data=None, expected=200):
        self.calls.append((method, path))
        if path.startswith('/rest/tenants?'):
            return [{'code': CODE, 'status': 'active'}] if self.tenant else []
        if path == '/accounts/tenants':
            assert not self.tenant and expected == 201
            self.tenant = True
            self.mods.update(data['modules'])
            return {'leader': self.create(LEADER)}
        if path == '/rest/rpc/set_tenant_module':
            self.mods.add(data['module'])
            return {}
        if path == '/rest/rpc/my_modules':
            return list(self.mods)
        username = STAFF if path.startswith('/accounts/staff') else LEADER
        if method == 'GET':
            return [{'username': username, 'id': UID, 'enabled': username not in self.disabled,
                     'role': 'officer', 'manageable': True}] if username in self.users else []
        if method == 'POST':
            if path.endswith('/reset-password'):
                assert username in self.users
            else:
                assert username not in self.users and expected == 201
            return self.create(username)
        raise AssertionError(path)


class DemoAccountsTest(unittest.TestCase):
    def run_demo(self, api, **kwargs):
        return provision(api, 'admin', 'admin-pass', PASS, **kwargs)

    def test_new_tenant_independent(self):
        api = FakeApi(False, False, False)
        self.assertEqual(self.run_demo(api)['staff'], STAFF + '-token')
        self.assertEqual(api.mods, {MOD})

    def test_existing_tenant_missing_leader_and_staff(self):
        api = FakeApi(True, False, False)
        self.run_demo(api, with_xa=True)
        self.assertEqual(api.mods, {MOD, 'xa'})
        self.assertNotIn(('POST', '/accounts/tenants'), api.calls)

    def test_existing_valid_accounts_reused(self):
        api = FakeApi()
        self.run_demo(api)
        self.assertFalse(any(path.startswith('/accounts/') and method == 'POST' for method, path in api.calls))

    def test_existing_wrong_password_no_reset_default(self):
        api = FakeApi()
        api.users[LEADER] = 'wrong'
        with self.assertRaises(DemoError):
            self.run_demo(api)
        self.assertFalse(any(path.endswith('/reset-password') for _, path in api.calls))

    def test_explicit_reset_both_accounts(self):
        api = FakeApi()
        api.users = {LEADER: 'old', STAFF: 'old'}
        self.run_demo(api, reset=True)
        self.assertEqual(api.users, {LEADER: PASS, STAFF: PASS})
        self.assertEqual(sum(path.endswith('/reset-password') for _, path in api.calls), 2)

    def test_locked_account_never_reset(self):
        api = FakeApi()
        api.disabled.add(LEADER)
        with self.assertRaises(DemoError):
            self.run_demo(api, reset=True)
        self.assertFalse(any(path.endswith('/reset-password') for _, path in api.calls))

    def test_first_password_failure_stops(self):
        api = FakeApi(True, False, False)
        api.first_status = 429
        with self.assertRaisesRegex(DemoError, '429'):
            self.run_demo(api)
        self.assertNotIn(('POST', '/accounts/staff'), api.calls)

    def test_missing_module_before_mutation(self):
        api = FakeApi()
        api.installed = {MOD}
        with self.assertRaises(DemoError):
            self.run_demo(api, with_xa=True)
        self.assertEqual(api.calls, [])

    def test_remote_endpoint_rejected(self):
        with self.assertRaises(DemoError):
            Api('https://example.invalid', 'http://localhost:8080')
