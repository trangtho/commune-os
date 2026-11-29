# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Khởi tạo tài khoản demo qua API công khai của lõi, không truy cập DB/Keycloak Admin."""
import base64
import json
import os
import re
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, build_opener, HTTPRedirectHandler, ProxyHandler

MOD = 'quan-ly-thiet-bi'
CODE = MOD + '-thu'
LEADER = 'lanhdao.' + CODE
STAFF = 'nhanvien.' + CODE


class DemoError(Exception):
    pass


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def env_file():
    try:
        with open('.env', encoding='utf-8') as f:
            return {k: v.strip().strip('"\'') for k, v in
                    (line.rstrip('\n').split('=', 1) for line in f if re.match(r'^[A-Z_][A-Z_0-9]*=', line))}
    except FileNotFoundError:
        return {}


class Api:
    def __init__(self, gw, kc):
        self.gw, self.kc = gw.rstrip('/'), kc.rstrip('/')
        # Demo only: never send credentials to remote hosts or follow redirects.
        for url in (self.gw, self.kc):
            p = urlsplit(url)
            if p.scheme not in ('http', 'https') or p.hostname not in ('localhost', '127.0.0.1', '::1') or p.username or p.password or p.path or p.query or p.fragment:
                raise DemoError('Chỉ hỗ trợ demo localhost; không chạy trên máy chủ thật.')
        self.opener = build_opener(ProxyHandler({}), NoRedirect())

    def request(self, method, path, token=None, data=None, form=False):
        headers = {'Accept': 'application/json'}
        if token:
            headers['Authorization'] = 'Bearer ' + token
        raw = None
        if data is not None:
            headers['Content-Type'] = 'application/x-www-form-urlencoded' if form else 'application/json'
            raw = (urlencode(data) if form else json.dumps(data)).encode()
        req = Request((self.kc if form else self.gw) + path, data=raw, headers=headers, method=method)
        try:
            with self.opener.open(req, timeout=15) as r:
                status, body = r.status, r.read(2_000_000)
        except HTTPError as e:
            status, body = e.code, e.read(2_000_000)
        except (URLError, TimeoutError, OSError):
            return 0, None
        try:
            return status, json.loads(body)
        except (ValueError, UnicodeError):
            return status, None

    def require(self, method, path, token=None, data=None, expected=200):
        status, body = self.request(method, path, token, data)
        if status != expected:
            # Do not print response bodies: account endpoints can contain temporary passwords.
            raise DemoError(f'{method} {path}: HTTP {status or "không kết nối"}. Kiểm tra gateway/accounts và quyền gọi API.')
        return body

    def ready(self, wanted):
        for i in range(15):
            status, body = self.request('GET', '/public/rpc/public_platform')
            if status == 200 and isinstance(body, dict) and isinstance(body.get('modules'), list):
                installed = {m.get('name') for m in body['modules'] if isinstance(m, dict)}
                if not set(wanted) <= installed:
                    raise DemoError('Thiếu gói đã cài: ' + ', '.join(sorted(set(wanted) - installed)) + '. Kiểm tra COMMUNEOS_MODULES và make up.')
                return
            if status not in (0, 502, 503, 504):
                raise DemoError(f'Kiểm tra lõi public_platform: HTTP {status}, phản hồi không hợp lệ.')
            if i < 14:
                time.sleep(2)
        raise DemoError('Gateway chưa sẵn sàng sau khi chờ; kiểm tra make ready và log gateway.')

    def login(self, username, password, role, tenant=None):
        status, body = self.request('POST', '/realms/communeos/protocol/openid-connect/token', data={
            'grant_type': 'password', 'client_id': 'commune-app', 'username': username, 'password': password,
        }, form=True)
        if status != 200:
            desc = str(body.get('error_description', '')).lower() if isinstance(body, dict) else ''
            if 'disabled' in desc:
                raise DemoError(f'{username}: tài khoản bị khóa; không tự mở khóa.')
            if status in (400, 401) and isinstance(body, dict) and body.get('error') == 'invalid_grant':
                return None, 'chưa đổi mật khẩu tạm hoặc còn yêu cầu hồ sơ' if 'not fully set up' in desc else 'thông tin đăng nhập không hợp lệ'
            raise DemoError(f'Keycloak: {username}, HTTP {status or "không kết nối"}; kiểm tra realm/client và identity.')
        try:
            token = body['access_token']
            payload = token.split('.')[1]
            claims = json.loads(base64.urlsafe_b64decode(payload + '=' * (-len(payload) % 4)))
            roles = claims['realm_access']['roles']
            if claims.get('preferred_username') != username or role not in roles or (tenant is not None and (claims.get('tenant_id') != tenant or 'sys_admin' in roles or (role == 'officer' and 'leader' in roles))):
                raise ValueError('scope')
        except (KeyError, TypeError, ValueError, IndexError, AttributeError):
            raise DemoError(f'{username}: token không đúng vai trò/đơn vị demo; dừng.') from None
        # Tokens come directly from Keycloak; actual authorization remains with the core APIs.
        return token, ''


def account(api, actor, path, username, role, password, create, reset):
    rows = api.require('GET', path, actor)
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        raise DemoError(f'{path}: danh sách tài khoản không hợp lệ.')
    matches = [r for r in rows if r.get('username') == username]
    if len(matches) > 1:
        raise DemoError(f'{username}: tài khoản trùng; dừng.')
    if matches:
        row = matches[0]
        if row.get('enabled') is not True or (role == 'officer' and (row.get('role') != 'officer' or row.get('manageable') is not True)):
            raise DemoError(f'{username}: tài khoản khóa hoặc không thuộc quyền quản lý; dừng.')
        token, reason = api.login(username, password, role, CODE)
        if token:
            return token
        if not reset:
            raise DemoError(f'{username}: {reason}. Dùng đúng DEMO_PASSWORD hoặc chủ động chạy IOT_RESET_DEMO_PASSWORDS=1 make iot-portal-demo (chỉ tenant demo).')
        uid = row.get('id', '')
        if not re.fullmatch(r'[0-9a-fA-F-]{36}', uid):
            raise DemoError(f'{username}: ID tài khoản không hợp lệ.')
        response = api.require('POST', path + '/' + uid + '/reset-password', actor, {})
    else:
        response = api.require('POST', path, actor, create, expected=201)
    return finish_password(api, response, username, role, password)


def finish_password(api, response, username, role, password):
    if not isinstance(response, dict) or response.get('username') != username or not response.get('temporaryPassword'):
        raise DemoError(f'{username}: API không trả mật khẩu tạm đúng tài khoản.')
    status, _ = api.request('POST', '/accounts/first-password', data={
        'username': username, 'currentPassword': response['temporaryPassword'], 'newPassword': password,
    })
    if status != 200:
        hint = {400: 'kiểm tra chính sách mật khẩu', 401: 'mật khẩu tạm không hợp lệ', 403: 'tài khoản bị khóa', 409: 'kiểm tra yêu cầu hồ sơ hoặc đổi mật khẩu', 429: 'đợi 15 phút trước khi thử lại'}.get(status, 'kiểm tra log accounts và identity')
        raise DemoError(f'{username}: đổi mật khẩu lần đầu HTTP {status or 0}; {hint}.')
    token, reason = api.login(username, password, role, CODE)
    if not token:
        raise DemoError(f'{username}: đổi mật khẩu xong nhưng chưa đăng nhập được ({reason}). Kiểm tra hồ sơ Keycloak; không thử liên tục.')
    return token


def provision(api, admin_user, admin_pass, password, with_xa=False, reset=False):
    if not 8 <= len(password) <= 64 or not re.search(r'[A-Za-z]', password) or not re.search(r'[0-9]', password):
        raise DemoError('DEMO_PASSWORD phải dài 8–64 ký tự, có chữ và số.')
    wanted = [MOD] + (['xa'] if with_xa else [])
    api.ready(wanted)
    admin, reason = api.login(admin_user, admin_pass, 'sys_admin')
    if not admin:
        raise DemoError('Tài khoản quản trị .env không đăng nhập được: ' + reason + '. Không sửa tài khoản quản trị tự động.')
    tenants = api.require('GET', '/rest/tenants?code=eq.' + CODE + '&select=code,status', admin)
    if not isinstance(tenants, list) or len(tenants) > 1 or not all(isinstance(t, dict) for t in tenants):
        raise DemoError('Danh sách đơn vị demo không hợp lệ.')
    leader_path = '/accounts/tenants/' + CODE + '/leaders'
    if not tenants:
        response = api.require('POST', '/accounts/tenants', admin, {
            'code': CODE, 'name': 'Đơn vị thử Giám sát hạ tầng thông minh mô phỏng',
            'modules': wanted, 'leaderUsername': LEADER, 'leaderFullName': 'Lãnh đạo thử', 'leaderEmail': LEADER + '@example.invalid',
        }, expected=201)
        leader = finish_password(api, response.get('leader') if isinstance(response, dict) else None, LEADER, 'leader', password)
    else:
        if tenants[0].get('code') != CODE or tenants[0].get('status') != 'active':
            raise DemoError('Đơn vị demo không hoạt động; không tự mở khóa.')
        leader = account(api, admin, leader_path, LEADER, 'leader', password,
                         {'username': LEADER, 'fullName': 'Lãnh đạo thử', 'email': LEADER + '@example.invalid'}, reset)
    for mod in wanted:
        api.require('POST', '/rest/rpc/set_tenant_module', admin, {'tenant_code': CODE, 'module': mod, 'enabled': True})
    staff = account(api, leader, '/accounts/staff', STAFF, 'officer', password,
                    {'username': STAFF, 'firstName': 'Nhân viên', 'lastName': 'Thử', 'email': STAFF + '@example.invalid'}, reset)
    for token in (leader, staff):
        mods = api.require('POST', '/rest/rpc/my_modules', token, {})
        if not isinstance(mods, list) or not set(wanted) <= set(mods):
            raise DemoError('Tài khoản chưa thấy đủ gói nghiệp vụ của đơn vị.')
    return {'admin': admin, 'leader': leader, 'staff': staff}


def main():
    if sys.stdout.isatty():
        raise DemoError('Chạy qua make iot-portal-demo hoặc make iot-sdk-test; không in token trực tiếp.')
    env = env_file()
    get = lambda k, default='': os.environ.get(k) or env.get(k) or default
    if get('IOT_TENANT', CODE) != CODE:
        raise DemoError('Script chỉ phục vụ IOT_TENANT=' + CODE + '; không thay đổi tenant khác.')
    api = Api(get('GATEWAY_URL', 'http://localhost:' + get('GATEWAY_PORT', '9080')),
              get('KEYCLOAK_URL', get('KEYCLOAK_PUBLIC_URL', 'http://localhost:8080')))
    result = provision(api, get('COMMUNEOS_ADMIN_USERNAME'), get('COMMUNEOS_ADMIN_PASSWORD'),
                       os.environ.get('DEMO_PASSWORD') or 'Demo@2026!', os.environ.get('IOT_WITH_XA') == '1',
                       os.environ.get('IOT_RESET_DEMO_PASSWORDS') == '1')
    # stdout is captured by test.sh, never printed by the Make target.
    print(json.dumps(result))


if __name__ == '__main__':
    try:
        main()
    except DemoError as e:
        print('  LỖI  ' + str(e), file=sys.stderr)
        sys.exit(1)
