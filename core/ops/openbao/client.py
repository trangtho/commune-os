#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Stage result-provider secrets from an existing TLS OpenBao KV v2 server.
No secrets printed, no modification to .env, no automatic service restart.
"""
import argparse
import json
import os
import re
import secrets
import ssl
import tempfile
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

PATH = '/v1/secret/data/communeos/results'
KEYS = {'CITIZEN_RESULTS_TOKEN': 32, 'RESULTS_P12_PASSWORD': 12}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def validate_address(address):
    url = urlsplit(address)
    if url.scheme != 'https' or not url.hostname or url.username or url.password or url.path not in ('', '/') or url.query or url.fragment:
        raise ValueError('BAO_ADDR must be an HTTPS origin')
    return address.rstrip('/')


def private_read(path):
    p = Path(path)
    if os.name != 'nt' and p.stat().st_mode & 0o077:
        raise ValueError('Credential file must have permission 0600')
    value = p.read_text().strip()
    if not value or len(value) > 4096:
        raise ValueError('Invalid credential file')
    return value


def validate_values(data):
    if not isinstance(data, dict):
        raise ValueError('Invalid KV data')
    for key, minimum in KEYS.items():
        val = data.get(key)
        if not isinstance(val, str) or not re.fullmatch(r'[A-Za-z0-9_.-]{%d,256}' % minimum, val):
            raise ValueError('Missing or unsafe value: ' + key)
    return {key: data[key] for key in KEYS}


class Bao:
    def __init__(self, address, ca=None):
        self.address = validate_address(address)
        self.opener = urllib.request.build_opener(NoRedirect(), urllib.request.HTTPSHandler(context=ssl.create_default_context(cafile=ca)))
        self.token = None

    def request(self, path, body=None):
        headers = {'Content-Type': 'application/json'}
        if self.token:
            headers['X-Vault-Token'] = self.token
        req = urllib.request.Request(self.address + path, data=json.dumps(body).encode() if body is not None else None, headers=headers)
        with self.opener.open(req, timeout=10) as res:
            raw = res.read(65537)
            if len(raw) > 65536:
                raise ValueError('OpenBao response exceeds limit')
            return json.loads(raw) if raw else {}

    def login(self, role_file, secret_file):
        data = self.request('/v1/auth/approle/login', {'role_id': private_read(role_file), 'secret_id': private_read(secret_file)})
        self.token = data['auth']['client_token']
        if not isinstance(self.token, str) or not self.token:
            raise ValueError('Invalid login response')

    def read(self, version=None):
        data = self.request(PATH + (f'?version={version}' if version else ''))['data']
        return validate_values(data['data']), int(data['metadata']['version'])

    def rotate(self):
        old, version = self.read()
        old['CITIZEN_RESULTS_TOKEN'] = secrets.token_hex(32)
        result = self.request(PATH, {'options': {'cas': version}, 'data': old})
        return old, int(result['data']['version'])

    def revoke(self):
        if self.token:
            try:
                self.request('/v1/auth/token/revoke-self', {})
            finally:
                self.token = None


def stage(path, data):
    path = Path(path)
    if not re.fullmatch(r'\.env\.[A-Za-z0-9_-]+', path.name) or path.name == '.env.example':
        raise ValueError('Only a private .env.<name> overlay is allowed')
    if path.is_symlink():
        raise ValueError('Refusing symlink overlay')
    clean = validate_values(data)
    fd, temporary = tempfile.mkstemp(prefix='.env.bao-', dir=path.parent)
    try:
        if hasattr(os, 'fchmod'):
            os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            for key, value in clean.items():
                f.write(f'{key}={value}\n')
            f.flush()
            os.fsync(f.fileno())
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['stage', 'rotate'])
    parser.add_argument('--addr', default=os.getenv('BAO_ADDR', ''))
    parser.add_argument('--ca')
    parser.add_argument('--role-id-file', required=True)
    parser.add_argument('--secret-id-file', required=True)
    parser.add_argument('--out', default='.env.results')
    parser.add_argument('--version', type=int)
    args = parser.parse_args()
    if args.version is not None and (args.action != 'stage' or args.version <= 0):
        parser.error('--version only supports positive versions with stage')
    try:
        client = Bao(args.addr, args.ca)
        client.login(args.role_id_file, args.secret_id_file)
        try:
            data, version = client.rotate() if args.action == 'rotate' else client.read(args.version)
            stage(args.out, data)
            print(f'KV version {version} staged; apply the overlay to both services together.')
        finally:
            try:
                client.revoke()
            except Exception:
                print('Could not revoke short-lived AppRole token; check TTL.')
    except urllib.error.HTTPError as e:
        raise SystemExit(f'OpenBao rejected request (HTTP {e.code}); no secret printed.') from None
    except Exception:
        raise SystemExit('OpenBao operation failed; inspect TLS, credentials, policy and output path.') from None


if __name__ == '__main__':
    main()
