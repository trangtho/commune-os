# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Portable SHA256SUMS creation and verification (GNU sha256sum-compatible format)."""
import argparse
import hashlib
import re
from pathlib import Path


def digest(path: Path) -> str:
    with path.open('rb') as handle:
        checksum = hashlib.sha256()
        for block in iter(lambda: handle.read(1024 * 1024), b''):
            checksum.update(block)
        return checksum.hexdigest()


def payloads(directory: Path) -> dict[str, Path]:
    result = {}
    for path in directory.iterdir():
        if path.name != 'MANIFEST.txt' and path.suffix not in {'.dump', '.tgz'}:
            continue
        if path.is_symlink() or not path.is_file() or not re.fullmatch(r'[\w.-]+', path.name):
            raise ValueError(f'Tệp sao lưu không hợp lệ: {path.name}')
        result[path.name] = path
    if 'MANIFEST.txt' not in result or not any(p.endswith('.dump') for p in result):
        raise ValueError('Thiếu MANIFEST.txt hoặc dữ liệu cơ sở dữ liệu')
    return result


def write(directory: Path) -> None:
    files = payloads(directory)
    manifest = directory / 'SHA256SUMS'
    if manifest.is_symlink():
        raise ValueError('SHA256SUMS không được là liên kết')
    # Exclusive creation prevents accidental overwrite of a previous checksum file.
    with manifest.open('x', encoding='utf-8', newline='\n') as handle:
        for name, path in sorted(files.items()):
            handle.write(f'{digest(path)}  {name}\n')


def verify(directory: Path) -> None:
    files = payloads(directory)
    manifest = directory / 'SHA256SUMS'
    if manifest.is_symlink():
        raise ValueError('SHA256SUMS không được là liên kết')
    expected = {}
    for line in manifest.read_text(encoding='utf-8').splitlines():
        match = re.fullmatch(r'([0-9a-fA-F]{64}) [ *](?:\./)?([\w.-]+)', line)
        if not match or match[2] in expected:
            raise ValueError('SHA256SUMS có dòng không hợp lệ hoặc trùng lặp')
        expected[match[2]] = match[1].lower()
    if expected.keys() != files.keys():
        raise ValueError('Danh sách tệp không khớp SHA256SUMS')
    for name, path in files.items():
        if digest(path) != expected[name]:
            raise ValueError(f'Mã băm không khớp: {name}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['write', 'verify'])
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    try:
        {'write': write, 'verify': verify}[args.action](args.directory)
    except (OSError, ValueError) as exc:
        parser.exit(1, f'{exc}\n')
