# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import collections
import csv
import importlib.util
import shutil
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("snapshot", ROOT / "scripts/snapshot.py")
snapshot = importlib.util.module_from_spec(spec)
spec.loader.exec_module(snapshot)


class SnapshotTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.version, cls.meta, cls.tables = snapshot.load()

    def test_reference_counts_and_leading_zeroes(self):
        self.assertEqual([len(t) for t in self.tables.values()], [34, 3321, 10618])
        self.assertEqual(self.meta["built"], "2026-11-02")
        self.assertEqual(self.tables["tinh"][0]["ma_tinh"], "01")
        self.assertIn("00004", {w["ma_xa"] for w in self.tables["xa"]})

    def test_split_addresses_are_preserved(self):
        rows = self.tables["xa-cu-moi"]
        matches = [r for r in rows if r["ma_xa_cu"] == "00007"]
        self.assertEqual({r["ma_xa_moi"] for r in matches}, {"00008", "00025"})
        self.assertTrue(all(r["pham_vi"] != "toàn bộ" for r in matches))
        self.assertEqual(sum(not r["ma_xa_cu"] for r in rows), 32)
        targets = collections.defaultdict(set)
        for row in rows:
            if row["ma_xa_cu"]:
                targets[row["ma_xa_cu"]].add(row["ma_xa_moi"])
        self.assertEqual(sum(len(v) > 1 for v in targets.values()), 463)

    def test_snapshot_reproducible(self):
        self.assertEqual((ROOT.parent / "db/45-dia-gioi-du-lieu.sql").read_bytes(), snapshot.render().encode("utf-8"))

    def test_invalid_reference_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            shutil.copytree(ROOT / "data", root / "data")
            path = root / "data/xa-cu-moi.csv"
            with path.open(encoding="utf-8-sig", newline="") as file:
                reader = csv.DictReader(file)
                rows, columns = list(reader), reader.fieldnames
            rows[0]["ma_xa_moi"] = "99999"
            with path.open("w", encoding="utf-8-sig", newline="") as file:
                writer = csv.DictWriter(file, fieldnames=columns)
                writer.writeheader()
                writer.writerows(rows)
            with self.assertRaisesRegex(ValueError, "legacy target"):
                snapshot.load(root)


if __name__ == "__main__":
    unittest.main()
