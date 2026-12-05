# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Generate and validate a new module in a temporary directory without installing it."""
import hashlib
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def core_digest():
    h = hashlib.sha256()
    for p in sorted((ROOT / 'core').rglob('*')):
        if p.is_file() and '__pycache__' not in p.parts:
            h.update(str(p.relative_to(ROOT)).encode())
            h.update(b'\0')
            h.update(hashlib.sha256(p.read_bytes()).digest())
    return h.hexdigest()


def probe():
    before = core_digest()
    sdk = ROOT / 'core/sdk/module-sdk.mjs'
    with tempfile.TemporaryDirectory(prefix='communeos-module-probe-') as temp:
        name = 'minh-chung-sdk'
        # The probe must validate against all existing manifests, not only itself.
        import shutil
        target = Path(temp) / 'modules'
        shutil.copytree(ROOT / 'modules', target, ignore=shutil.ignore_patterns('__pycache__', 'node_modules'))
        while (target / name).exists():
            name += '-a'
        for args in (['create', name, '--title', 'Minh chứng SDK', '--kind', 'Đơn vị thử nghiệm'], ['validate']):
            subprocess.run(['node', str(sdk), *args, '--dir', str(target)], cwd=ROOT, check=True)
        generated = sorted(str(p.relative_to(target / name)) for p in (target / name).rglob('*') if p.is_file())
        if not {'module.json', 'test.sh', 'demo.sh'}.issubset(generated):
            raise RuntimeError('Generated module missing required files')
    after = core_digest()
    if before != after:
        raise RuntimeError('Core changed during probe')
    return {'module': name, 'files': generated, 'core_sha256_before': before, 'core_sha256_after': after,
            'core_unchanged': True, 'validated': True, 'runtime_installation': 'not_run'}


if __name__ == '__main__':
    print(json.dumps(probe(), ensure_ascii=False, indent=2))
