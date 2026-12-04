# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import tempfile
import unittest
from pathlib import Path
from checksums import digest, verify, write


class ChecksumsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for name in ['MANIFEST.txt', 'communeos.dump', 'storage-data.tgz']:
            (self.root / name).write_bytes(name.encode())

    def test_round_trip_and_tamper(self):
        write(self.root)
        verify(self.root)
        (self.root / 'storage-data.tgz').write_bytes(b'changed')
        with self.assertRaises(ValueError):
            verify(self.root)

    def test_legacy_format(self):
        (self.root / 'SHA256SUMS').write_text(''.join(
            f'{digest(path)}  ./{path.name}\n' for path in self.root.iterdir()
        ))
        verify(self.root)

    def test_missing_and_unlisted_file(self):
        write(self.root)
        (self.root / 'extra.tgz').write_bytes(b'new')
        with self.assertRaises(ValueError):
            verify(self.root)
        (self.root / 'extra.tgz').unlink()
        (self.root / 'communeos.dump').unlink()
        with self.assertRaises(ValueError):
            verify(self.root)

    def test_path_traversal(self):
        write(self.root)
        with (self.root / 'SHA256SUMS').open('a') as handle:
            handle.write(f'{"0" * 64}  ../file.dump\n')
        with self.assertRaises(ValueError):
            verify(self.root)
