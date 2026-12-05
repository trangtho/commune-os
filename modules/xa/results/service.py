# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Opt-in demo result provider for the existing Citizen Portal contract. No published host port."""
import hashlib
import hmac
import json
import os
import re
import tempfile
import urllib.error
import urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import urlsplit
from pades import make_pdf, sign_pdf, verify_pdf, MAX_PDF

ID = re.compile(r'[A-Za-z0-9_-]{1,100}')
ROUTE = re.compile(r'/results/([A-Za-z0-9_-]{1,100})(/file|/issue)?')


class RequestError(Exception):
    def __init__(self, status):
        self.status = status


def path_for(storage, identifier):
    if not ID.fullmatch(identifier):
        raise RequestError(404)
    return storage / (hashlib.sha256(identifier.encode()).hexdigest() + '.pdf')


def safe_token(header, token):
    return len(token) >= 32 and hmac.compare_digest(header.encode('utf-8'), ('Bearer ' + token).encode('utf-8'))


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def authorize(identifier, header):
    if not header.startswith('Bearer ') or len(header) > 16384:
        raise RequestError(401)
    # Only the fixed internal gateway is allowed. DB checks role, active module, tenant and completed status.
    req = urllib.request.Request('http://gateway:9080/rest/rpc/demo_result_issue_context',
                                 data=json.dumps({'p_id': identifier}).encode(),
                                 headers={'Authorization': header, 'Content-Type': 'application/json'}, method='POST')
    try:
        with urllib.request.build_opener(NoRedirect()).open(req, timeout=8) as res:
            obj = json.loads(res.read(16384))
    except urllib.error.HTTPError as e:
        raise RequestError(e.code if e.code in (401, 403, 404) else 502) from None
    except Exception:
        raise RequestError(502) from None
    if not isinstance(obj, dict) or obj.get('id') != identifier or not all(isinstance(obj.get(k), str) for k in ('tenant_code','title','completed_at')):
        raise RequestError(502)
    return obj


def publish_once(path, pdf):
    # Atomic no-clobber publication; concurrent/duplicate issue requests reuse the original bytes.
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(pdf)
            f.flush()
            os.fsync(f.fileno())
            f.close()
            try:
                os.link(temp, path)
            except FileExistsError:
                pass
        finally:
            temp.unlink(missing_ok=True)


class Handler(BaseHTTPRequestHandler):
    def setup(self):
        super().setup()
        self.request.settimeout(15)

    def log_message(self, *args):
        # Do not log dossier identifiers, bearer tokens or documents.
        pass

    def send_payload(self, status, body, mime='application/json; charset=utf-8'):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header('Content-Type', mime)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.end_headers()
        self.wfile.write(body)

    def dispatch(self, method):
        try:
            path = urlsplit(self.path).path
            if path == '/health' and method == 'GET':
                return self.send_payload(200, {'ok': True, 'mode': 'demo'})
            match = ROUTE.fullmatch(path)
            if not match:
                raise RequestError(404)
            identifier, suffix = match.groups()
            storage = self.server.storage
            file = path_for(storage, identifier)
            if method == 'POST' and suffix == '/issue':
                if self.headers.get('Content-Length', '0') not in ('0', ''):
                    raise RequestError(400)
                context = authorize(identifier, self.headers.get('Authorization', ''))
                if not file.exists():
                    pdf = sign_pdf(make_pdf(context), self.server.p12, self.server.password)
                    if not verify_pdf(pdf, self.server.root):
                        raise RequestError(503)
                    publish_once(file, pdf)
                if not self.verified(file):
                    raise RequestError(409)
                return self.send_payload(200, {'issued': True, 'demo': True})
            if method != 'GET' or suffix == '/issue':
                raise RequestError(405)
            if not safe_token(self.headers.get('Authorization', ''), self.server.token):
                raise RequestError(401)
            if not file.is_file():
                raise RequestError(404)
            data = self.read_pdf(file)
            ok = verify_pdf(data, self.server.root)
            if suffix == '/file':
                if not ok:
                    raise RequestError(409)
                return self.send_payload(200, data, 'application/pdf')
            return self.send_payload(200, {
                'title': 'Phiếu kết quả mô phỏng (PAdES)', 'verification': 'verified' if ok else 'unverified',
                'signer': 'Dịch vụ ký thử nghiệm CommuneOS',
                'signedAt': datetime.fromtimestamp(file.stat().st_mtime, timezone.utc).isoformat(),
                'reference': hashlib.sha256(data).hexdigest(), 'trustScope': 'demo-ca',
            })
        except RequestError as e:
            self.send_payload(e.status, {'message': 'Không thể thực hiện yêu cầu kết quả'})
        except Exception:
            self.send_payload(503, {'message': 'Dịch vụ ký thử nghiệm không khả dụng'})

    def read_pdf(self, file):
        if file.stat().st_size > MAX_PDF:
            raise RequestError(409)
        return file.read_bytes()

    def verified(self, file):
        return verify_pdf(self.read_pdf(file), self.server.root)

    def do_GET(self):
        self.dispatch('GET')

    def do_POST(self):
        self.dispatch('POST')


def main():
    if os.environ.get('DEMO_MODE') != 'true':
        raise SystemExit('Demo signer is disabled outside DEMO_MODE=true')
    token = os.environ.get('CITIZEN_RESULTS_TOKEN', '')
    password = os.environ.get('RESULTS_P12_PASSWORD', '')
    if len(token) < 32 or len(password) < 12:
        raise SystemExit('Missing strong result provider secrets')
    storage, p12, root = Path('/data'), Path('/keys/signer.p12'), Path('/keys/root.crt')
    if not p12.is_file() or not root.is_file() or not os.access(storage, os.W_OK):
        raise SystemExit('Signing keys or storage are not ready')
    # Fail startup if the certificate and configured CA do not work together.
    check = {'id': 'STARTUP-CHECK', 'tenant_code': 'demo', 'title': 'Kiểm tra', 'completed_at': 'demo'}
    if not verify_pdf(sign_pdf(make_pdf(check), p12, password), root):
        raise SystemExit('Demo signing self-check failed')
    server = HTTPServer(('0.0.0.0', 3000), Handler)
    server.storage, server.p12, server.root, server.password, server.token = storage, p12, root, password, token
    server.serve_forever()


if __name__ == '__main__':
    main()
