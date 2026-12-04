# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Check registry manifests without pulling image layers or touching volumes."""
import argparse
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def docker_json(*args):
    return json.loads(subprocess.check_output(['docker', *args], cwd=ROOT, text=True, timeout=180))


def platforms(manifest, config=None):
    if 'manifests' in manifest:
        candidates = [m.get('platform', {}) for m in manifest['manifests']]
    else:
        candidates = [config or {}]
    return {f"{p['os']}/{p['architecture']}" for p in candidates if p.get('os') and p.get('architecture')}


def images():
    config = docker_json('compose', '--profile', '*', 'config', '--format', 'json')
    result = {svc['image'] for svc in config['services'].values() if svc.get('image') and not svc.get('build')}
    for folder in ('apps', 'core', 'modules'):
        for path in (ROOT / folder).rglob('Dockerfile'):
            if any(p in {'node_modules', '.nuxt', '.output', '.git'} for p in path.parts):
                continue
            for base in re.findall(r'^FROM\s+([^\s]+)', path.read_text(encoding='utf-8'), re.M):
                if ':' in base:
                    result.add(base)
    return sorted(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', action='append', choices=['linux/amd64', 'linux/arm64'])
    args = parser.parse_args()
    required = set(args.platform or ['linux/amd64', 'linux/arm64'])
    failed = False
    for image in images():
        try:
            manifest = docker_json('buildx', 'imagetools', 'inspect', '--raw', image)
            config = None if 'manifests' in manifest else docker_json(
                'buildx', 'imagetools', 'inspect', '--format', '{{json .Image}}', image
            )
            present = platforms(manifest, config)
            missing = required - present
            print(f'{image}: {", ".join(sorted(present)) or "unknown"}', flush=True)
            if missing:
                failed = True
                print(f'  MISSING: {", ".join(sorted(missing))}', flush=True)
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            failed = True
            print(f'{image}: UNKNOWN (registry or CLI error: {exc})', flush=True)
    return int(failed)


if __name__ == '__main__':
    raise SystemExit(main())
