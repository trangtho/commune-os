# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Run an allowlisted set of local checks and record observed exit codes, not invented metrics."""
import argparse
from datetime import datetime, timezone
import json
import hashlib
import os
from pathlib import Path
import platform
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
CHECKS = [
    ('module-probe', [sys.executable, 'core/analytics/module_probe.py']),
    ('sdk', ['node', '--test', 'core/tests/module-sdk.test.mjs']),
    ('analysis-unit', [sys.executable, '-m', 'unittest', 'discover', '-s', 'core/analytics', '-p', 'test_*.py']),
    ('workload-unit', ['node', '--experimental-strip-types', '--test', 'core/tests/workload.test.mjs']),
    ('architecture', ['node', '--experimental-strip-types', '--import', './core/tests/source-match.mjs', '--test',
                      'core/tests/architecture.test.mjs', 'core/tests/demo-login.test.mjs', 'core/tests/ocr.test.mjs',
                      'core/tests/source-match.test.mjs', 'core/tests/extensions-architecture.test.mjs']),
    ('competitive', ['node', '--test', 'core/tests/competitive-features.test.mjs']),
    ('citizen', ['npm', '--prefix', 'apps/citizen', 'test']),
    ('commune', ['npm', '--prefix', 'apps/commune', 'test']),
]
# Separate integration checks must never be implied by a successful static check.
UNRUN = ['prettier', 'db-migration', 'analysis-sql', 'flowable-runtime', 'pades-runtime', 'openbao-runtime', 'portal-e2e']


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True).strip()


def source_digest():
    paths = subprocess.check_output(['git', 'ls-files', '-co', '--exclude-standard', '-z'], cwd=ROOT)
    h = hashlib.sha256()
    for raw in sorted(set(paths.split(b'\0')) - {b''}):
        path = ROOT / os.fsdecode(raw)
        if path.is_file() and not path.is_symlink():
            h.update(raw + b'\0' + hashlib.sha256(path.read_bytes()).digest())
    return h.hexdigest()


def run_check(key, command):
    print(f'== {key}', flush=True)
    start = time.monotonic()
    code = None
    status = 'not_run'
    try:
        # Never embed stdout/stderr in the portable report: may include local paths or secrets.
        code = subprocess.run(command, cwd=ROOT, timeout=180, check=False).returncode
        status = 'passed' if code == 0 else 'failed'
    except subprocess.TimeoutExpired:
        status = 'failed'
    except FileNotFoundError:
        pass
    return {'id': key, 'status': status, 'exit_code': code, 'duration_ms': round((time.monotonic() - start) * 1000)}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output', required=True, type=Path)
    args = p.parse_args()
    out = args.output.resolve()
    if out.exists():
        p.error('Output already exists; choose a new report file')
    commit = git('rev-parse', 'HEAD')
    dirty = bool(git('status', '--porcelain', '--untracked-files=normal'))
    report = {'schema': 1, 'commit': commit, 'dirty': dirty, 'source_tree_sha256': source_digest(), 'generated_at': datetime.now(timezone.utc).isoformat(),
              'environment': {'os': platform.system(), 'arch': platform.machine(), 'python': platform.python_version(),
                              'node': subprocess.check_output(['node', '--version'], text=True).strip(),
                              'ci': os.getenv('GITHUB_ACTIONS') == 'true', 'run_id': os.getenv('GITHUB_RUN_ID', '')},
              'checks': [run_check(key, cmd) for key, cmd in CHECKS]}
    report['checks'] += [{'id': key, 'status': 'not_run', 'exit_code': None, 'duration_ms': None} for key in UNRUN]
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open('x', encoding='utf-8') as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
        f.write('\n')
    print(f'Report: {out}')
    return int(any(c['status'] != 'passed' for c in report['checks'][:len(CHECKS)]))


if __name__ == '__main__':
    sys.exit(main())
