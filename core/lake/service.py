# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Hồ dữ liệu của lõi (nguyên lý Phân tách theo vòng đời dữ liệu).

Chuyển (export): mỗi LAKE_INTERVAL giây, hỏi lõi các phân vùng (tập dữ liệu, đơn vị, ngày đã khép sổ) cần chuyển
(api.system_lake_pending), đọc dòng (api.system_lake_rows), ghi Parquet nén zstd bằng DuckDB, lưu vào kho S3 của lõi
(bucket communeos-lake, khóa tenant=<mã>/dataset=<tập>/day=<ngày>/<16 ký tự sha256>.parquet), đọc lại kiểm SHA-256 rồi
ghi nhận (api.system_lake_commit, lõi đối chiếu số dòng). Gọi lõi qua PostgREST bằng X-Workflow-Token như dịch vụ điều
phối; dịch vụ không có quyền đọc thẳng cơ sở dữ liệu.

Phân tích (qua cổng APISIX, đã kiểm JWT):
  GET /lake/datasets                      tập dữ liệu và phân vùng người gọi được xem
  GET /lake/<tập>/daily?from=&to=         số dòng theo ngày và theo chiều phân tích của tập (dimension)
Dịch vụ lấy danh mục phân vùng bằng chính token của người gọi (api.lake_partitions, lõi lọc theo đơn vị), tải đúng các
tệp đó, kiểm lại SHA-256 với bản ghi của lõi (tệp bị sửa thì từ chối) rồi truy vấn bằng DuckDB trong bộ nhớ: phân tích
lịch sử không chạy trên cơ sở dữ liệu nghiệp vụ.

  python service.py           chạy dịch vụ (HTTP cổng 3000 + chuyển định kỳ)
  python service.py --once    chuyển một lượt rồi thoát (make lake-export)
"""
import datetime as dt
import hashlib
import hmac
import json
import os
import re
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import duckdb

REST = os.environ.get('REST_URL', 'http://rest:3000').rstrip('/')
TOKEN = os.environ.get('WORKFLOW_TOKEN', '')
S3 = os.environ.get('S3_ENDPOINT', 'http://storage:8333').rstrip('/')
BUCKET = os.environ.get('LAKE_BUCKET', 'communeos-lake')
ACCESS = os.environ.get('S3_ACCESS_KEY', '')
SECRET = os.environ.get('S3_SECRET_KEY', '')
INTERVAL = max(30, int(os.environ.get('LAKE_INTERVAL', '600')))
BATCH = max(1, min(500, int(os.environ.get('LAKE_BATCH', '100'))))
MAX_DAYS = 400  # phân tích tối đa 400 ngày mỗi lần gọi
NAME_RE = re.compile(r'^[a-z][a-z0-9_]{0,40}$')
COL_RE = re.compile(r'^[a-z][a-z0-9_]{0,62}$')
state = {'last_run': None, 'last_error': None, 'exported': 0}


def log(event, **kw):
    print(json.dumps({'event': event, 'at': dt.datetime.now(dt.timezone.utc).isoformat(timespec='seconds'), **kw},
                     ensure_ascii=False), flush=True)


# ---------- Gọi lõi (PostgREST) ----------
class HttpError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def rest(path, body=None, auth=None, timeout=60):
    headers = {'Content-Type': 'application/json', 'Accept': 'application/json'}
    if auth:
        headers['Authorization'] = auth
    else:
        headers['X-Workflow-Token'] = TOKEN
    req = urllib.request.Request(f'{REST}/{path}', data=None if body is None else json.dumps(body).encode(),
                                 headers=headers, method='GET' if body is None else 'POST')
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read() or b'null')
    except urllib.error.HTTPError as e:
        try:
            msg = json.loads(e.read()).get('message') or str(e)
        except Exception:
            msg = str(e)
        raise HttpError(e.code, msg) from None


# ---------- Kho S3 (SeaweedFS của lõi), ký AWS SigV4 ----------
def _sign(key, msg):
    return hmac.new(key, msg.encode(), hashlib.sha256).digest()


def s3(method, key='', body=b''):
    url = urllib.parse.urlsplit(f'{S3}/{BUCKET}/{key}' if key else f'{S3}/{BUCKET}')
    now = dt.datetime.now(dt.timezone.utc)
    amz, day = now.strftime('%Y%m%dT%H%M%SZ'), now.strftime('%Y%m%d')
    payload = hashlib.sha256(body).hexdigest()
    path = urllib.parse.quote(url.path, safe='/')
    canonical = '\n'.join([method, path, '', f'host:{url.netloc}', f'x-amz-content-sha256:{payload}',
                           f'x-amz-date:{amz}', '', 'host;x-amz-content-sha256;x-amz-date', payload])
    scope = f'{day}/us-east-1/s3/aws4_request'
    to_sign = '\n'.join(['AWS4-HMAC-SHA256', amz, scope, hashlib.sha256(canonical.encode()).hexdigest()])
    k = _sign(_sign(_sign(_sign(f'AWS4{SECRET}'.encode(), day), 'us-east-1'), 's3'), 'aws4_request')
    sig = hmac.new(k, to_sign.encode(), hashlib.sha256).hexdigest()
    headers = {'x-amz-date': amz, 'x-amz-content-sha256': payload,
               'Authorization': f'AWS4-HMAC-SHA256 Credential={ACCESS}/{scope}, '
                                f'SignedHeaders=host;x-amz-content-sha256;x-amz-date, Signature={sig}'}
    req = urllib.request.Request(f'{S3}{path}', data=body if method == 'PUT' else None, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def ensure_bucket():
    status, _ = s3('HEAD')
    if status == 404:
        status, body = s3('PUT')
        if status not in (200, 409):
            raise RuntimeError(f'Không tạo được bucket {BUCKET}: {status} {body[:200]!r}')


# ---------- Chuyển dữ liệu xuống hồ ----------
def to_parquet(rows):
    """Ghi các dòng (JSON) thành Parquet nén zstd bằng DuckDB; trả nội dung tệp."""
    with tempfile.TemporaryDirectory() as tmp:
        src, out = os.path.join(tmp, 'rows.json'), os.path.join(tmp, 'part.parquet')
        with open(src, 'w', encoding='utf-8') as f:
            json.dump(rows, f, ensure_ascii=False)
        with duckdb.connect(':memory:', config={'threads': '2', 'memory_limit': '256MB'}) as con:
            con.execute(f"COPY (SELECT * FROM read_json_auto('{src}', format='array') ORDER BY ts) "
                        f"TO '{out}' (FORMAT parquet, COMPRESSION zstd)")
        with open(out, 'rb') as f:
            return f.read()


def export_once():
    ensure_bucket()
    done = 0
    while True:
        pending = rest('rpc/system_lake_pending', {'p_limit': BATCH}) or []
        if not pending:
            break
        for p in pending:
            rows = rest('rpc/system_lake_rows', {'p_dataset': p['dataset'], 'p_tenant': p['tenant_id'],
                                                 'p_day': p['day']}, timeout=300)
            if not rows:
                continue
            data = to_parquet(rows)
            digest = hashlib.sha256(data).hexdigest()
            key = f"tenant={p['tenant_code']}/dataset={p['dataset']}/day={p['day']}/{digest[:16]}.parquet"
            status, body = s3('PUT', key, data)
            if status != 200:
                raise RuntimeError(f'Kho từ chối lưu {key}: {status} {body[:200]!r}')
            status, back = s3('GET', key)
            if status != 200 or hashlib.sha256(back).hexdigest() != digest:
                raise RuntimeError(f'Đọc lại {key} không khớp SHA-256')
            rest('rpc/system_lake_commit', {'p_dataset': p['dataset'], 'p_tenant': p['tenant_id'], 'p_day': p['day'],
                                            'p_key': key, 'p_sha256': digest, 'p_rows': len(rows)})
            log('lake_exported', dataset=p['dataset'], tenant=p['tenant_code'], day=p['day'], rows=len(rows),
                bytes=len(data), sha256=digest)
            done += 1
        if len(pending) < BATCH:
            break
    return done


def export_loop():
    time.sleep(20)
    while True:
        try:
            n = export_once()
            state.update(last_run=time.time(), last_error=None, exported=state['exported'] + n)
        except Exception as e:  # lần sau thử lại; lỗi hiện ở /health
            state.update(last_run=time.time(), last_error=str(e)[:300])
            log('lake_export_failed', error=str(e)[:300])
        time.sleep(INTERVAL)


# ---------- Phân tích ----------
def parse_day(value, default):
    if not value:
        return default
    try:
        return dt.date.fromisoformat(value)
    except ValueError:
        raise HttpError(400, 'Ngày phải theo dạng YYYY-MM-DD') from None


def partitions(auth, dataset=None, start=None, end=None):
    q = ['select=dataset,dataset_title,module,dimension,tenant_code,day,row_count,sha256,object_key',
         'order=day.asc,tenant_code.asc']
    if dataset:
        q.append(f'dataset=eq.{dataset}')
    if start:
        q.append(f'day=gte.{start.isoformat()}')
    if end:
        q.append(f'day=lte.{end.isoformat()}')
    return rest('lake_partitions?' + '&'.join(q), auth=auth)


def datasets(auth):
    out = {}
    for p in partitions(auth):
        d = out.setdefault(p['dataset'], {'name': p['dataset'], 'title': p['dataset_title'], 'module': p['module'],
                                          'dimension': p['dimension'], 'partitions': 0, 'rows': 0,
                                          'first_day': p['day'], 'last_day': p['day'], 'tenants': set()})
        d['partitions'] += 1
        d['rows'] += p['row_count']
        d['last_day'] = max(d['last_day'], p['day'])
        d['first_day'] = min(d['first_day'], p['day'])
        d['tenants'].add(p['tenant_code'])
    for d in out.values():
        d['tenants'] = len(d['tenants'])
    return {'bucket': BUCKET, 'format': 'parquet (zstd)', 'datasets': sorted(out.values(), key=lambda d: d['name'])}


def daily(auth, dataset, query):
    if not NAME_RE.match(dataset):
        raise HttpError(404, 'Không có tập dữ liệu này')
    today = dt.date.today()
    end = parse_day(query.get('to', [''])[0], today - dt.timedelta(days=1))
    start = parse_day(query.get('from', [''])[0], end - dt.timedelta(days=89))
    if start > end or (end - start).days >= MAX_DAYS:
        raise HttpError(400, f'Khoảng ngày không hợp lệ (tối đa {MAX_DAYS} ngày)')
    parts = partitions(auth, dataset, start, end)
    result = {'dataset': dataset, 'from': start.isoformat(), 'to': end.isoformat(), 'partitions': len(parts),
              'rows': 0, 'source': f's3://{BUCKET}', 'verified_sha256': 0, 'daily': [], 'by_dimension': [],
              'by_tenant': []}
    if not parts:
        return result
    dim = parts[0]['dimension']
    if dim and not COL_RE.match(dim):
        dim = None
    with tempfile.TemporaryDirectory() as tmp:
        files = []
        for i, p in enumerate(parts):
            status, data = s3('GET', p['object_key'])
            if status != 200:
                raise HttpError(503, f'Không đọc được phân vùng {p["day"]} của {p["tenant_code"]} trong hồ dữ liệu')
            if hashlib.sha256(data).hexdigest() != p['sha256']:
                log('lake_integrity_failed', key=p['object_key'])
                raise HttpError(409, f'Phân vùng {p["day"]} của {p["tenant_code"]} không khớp SHA-256 đã ghi nhận')
            path = os.path.join(tmp, f'{i}.parquet')
            with open(path, 'wb') as f:
                f.write(data)
            files.append((path, p['tenant_code'], p['day']))
        result['verified_sha256'] = len(files)
        with duckdb.connect(':memory:', config={'threads': '2', 'memory_limit': '512MB'}) as con:
            union = ' UNION ALL '.join(
                f"SELECT '{t}' AS _tenant, DATE '{d}' AS _day, * FROM read_parquet('{path}')" for path, t, d in files)
            con.execute(f'CREATE VIEW lake AS {union}')
            result['rows'] = con.execute('SELECT count(*) FROM lake').fetchone()[0]
            result['daily'] = [{'day': d.isoformat(), 'rows': n} for d, n in
                               con.execute('SELECT _day, count(*) FROM lake GROUP BY 1 ORDER BY 1').fetchall()]
            result['by_tenant'] = [{'tenant_code': t, 'rows': n} for t, n in
                                   con.execute('SELECT _tenant, count(*) FROM lake GROUP BY 1 ORDER BY 2 DESC, 1')
                                   .fetchall()]
            if dim:
                result['dimension'] = dim
                result['by_dimension'] = [{'value': str(v), 'rows': n} for v, n in con.execute(
                    f'SELECT "{dim}", count(*) FROM lake GROUP BY 1 ORDER BY 2 DESC, 1 LIMIT 20').fetchall()]
    return result


class Handler(BaseHTTPRequestHandler):
    server_version = 'communeos-lake'

    def log_message(self, *args):
        pass

    def send(self, status, body):
        data = json.dumps(body, ensure_ascii=False, default=str).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        parts = [p for p in url.path.split('/') if p]
        rid = re.sub(r'[^\w-]', '', self.headers.get('X-Request-Id', ''))[:64]
        try:
            if parts in (['health'], ['lake', 'health']):
                ok = state['last_error'] is None
                return self.send(200, {'ok': ok, 'last_run': state['last_run'], 'last_error': state['last_error'],
                                       'exported': state['exported'], 'interval': INTERVAL})
            auth = self.headers.get('Authorization', '')
            if not auth.startswith('Bearer '):
                raise HttpError(401, 'Cần đăng nhập')
            if parts == ['lake', 'datasets']:
                return self.send(200, datasets(auth))
            if len(parts) == 3 and parts[0] == 'lake' and parts[2] == 'daily':
                return self.send(200, daily(auth, parts[1], urllib.parse.parse_qs(url.query)))
            raise HttpError(404, 'Không có đường dẫn này')
        except HttpError as e:
            status = e.status if e.status in (400, 401, 403, 404, 409, 503) else 502
            self.send(status, {'message': str(e)})
        except Exception as e:
            log('lake_request_failed', requestId=rid, error=str(e)[:300])
            self.send(500, {'message': 'Lỗi dịch vụ hồ dữ liệu', 'requestId': rid})


if __name__ == '__main__':
    if not TOKEN or not ACCESS or not SECRET:
        sys.exit('Thiếu WORKFLOW_TOKEN, S3_ACCESS_KEY hoặc S3_SECRET_KEY')
    if '--once' in sys.argv:
        n = export_once()
        print(f'Đã chép {n} phân vùng sang hồ dữ liệu')
        sys.exit(0)
    threading.Thread(target=export_loop, daemon=True).start()
    log('lake_started', bucket=BUCKET, interval=INTERVAL)
    ThreadingHTTPServer(('0.0.0.0', int(os.environ.get('PORT', '3000'))), Handler).serve_forever()
