# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Validate vendored CSVs and generate deterministic, transactional psql snapshot."""
import argparse
import collections
import csv
import datetime
import hashlib
import io
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = {"tinh": "provinces", "xa": "wards", "xa-cu-moi": "legacy"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def load(root=ROOT):
    data = root / "data"
    raw = {name: (data / (name + ".csv")).read_bytes() for name in FILES}
    meta_raw = (data / "meta.json").read_bytes()
    meta = json.loads(meta_raw)
    tables = {}
    for name, content in raw.items():
        reader = csv.DictReader(io.StringIO(content.decode("utf-8-sig")))
        rows = list(reader)
        require(reader.fieldnames == meta["files"][name]["cols"], f"{name}: columns")
        require(len(rows) == meta["files"][name]["rows"], f"{name}: count")
        require(all(None not in r and all(v is not None for v in r.values()) for r in rows), f"{name}: malformed")
        require(len({tuple(r.values()) for r in rows}) == len(rows), f"{name}: duplicates")
        tables[name] = rows
    p, w, old = (tables[k] for k in FILES)
    provinces = {r["ma_tinh"]: r for r in p}
    wards = {r["ma_xa"]: r for r in w}
    require(len(provinces) == len(p) and len(wards) == len(w), "duplicate code")
    counts = collections.Counter(r["ma_tinh"] for r in w)
    for r in p:
        require(re.fullmatch(r"[0-9]{2}", r["ma_tinh"]) and counts[r["ma_tinh"]] == int(r["so_don_vi_cap_xa"]), "province count/code")
    for r in w:
        require(re.fullmatch(r"[0-9]{5}", r["ma_xa"]) and re.fullmatch(r"[0-9]{5}", r["ma_buu_chinh"]), "ward/postal code")
        require(r["ma_tinh"] in provinces and r["ten_tinh"] == provinces[r["ma_tinh"]]["ten_day_du"], "ward province")
    for r in old:
        require(not r["ma_xa_cu"] or re.fullmatch(r"[0-9]{5}", r["ma_xa_cu"]), "legacy code")
        require(r["ma_xa_moi"] in wards and wards[r["ma_xa_moi"]]["ma_tinh"] == r["ma_tinh"], "legacy target")
    digest = hashlib.sha256()
    for name, content in [*raw.items(), ("meta", meta_raw)]:
        digest.update(name.encode() + b"\0" + hashlib.sha256(content).digest())
    return digest.hexdigest(), meta, tables


def literal(value):
    return "'" + value.replace("'", "''") + "'"


def render(root=ROOT):
    version, meta, tables = load(root)
    built = datetime.date.fromisoformat(meta["built"])
    law = datetime.datetime.strptime(meta["law_date"], "%d/%m/%Y").date()
    out = ["-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors",
           "-- SPDX-FileCopyrightText: Địa Chỉ Việt (diachiviet.com)",
           "-- SPDX-FileCopyrightText: 2021 Thang Le Quoc",
           "-- SPDX-License-" + "Identifier: Apache-2.0 AND CC-BY-4.0 AND MIT",
           "-- Generated from data/*.csv by scripts/snapshot.py; source: https://diachiviet.com/du-lieu-mo/",
           "-- See data/UPSTREAM-NOTICE. Do not edit manually.", "BEGIN;",
           "SET LOCAL standard_conforming_strings = on;",
           "INSERT INTO dia_gioi.datasets (id,built,law_date,metadata) VALUES (" +
           ",".join(map(literal, [version, str(built), str(law), json.dumps(meta, ensure_ascii=False, separators=(",", ":"))])) +
           ") ON CONFLICT (id) DO NOTHING;"]
    for name, table in FILES.items():
        cols = meta["files"][name]["cols"]
        columns = ["dataset_id"] + (["row_no"] if name == "xa-cu-moi" else []) + cols
        out.append(f"CREATE TEMP TABLE import_{table} (LIKE dia_gioi.{table}) ON COMMIT DROP;")
        out.append(f"COPY import_{table} ({','.join(columns)}) FROM STDIN WITH (FORMAT csv);")
        stream = io.StringIO(newline="")
        writer = csv.writer(stream, lineterminator="\n")
        for i, row in enumerate(tables[name], 1):
            values = [version] + ([i] if name == "xa-cu-moi" else []) + [row[c] for c in cols]
            writer.writerow(values)
        out.append(stream.getvalue().rstrip("\n"))
        out.append(r"\.")
        out.append(f"INSERT INTO dia_gioi.{table} SELECT * FROM import_{table} WHERE true ON CONFLICT DO NOTHING;")
        # Existing version must match the source exactly before activation.
        out.append(f"DO $$ BEGIN IF EXISTS (SELECT * FROM import_{table} EXCEPT SELECT * FROM dia_gioi.{table} WHERE dataset_id='{version}') OR "
                   f"(SELECT count(*) FROM dia_gioi.{table} WHERE dataset_id='{version}') <> {len(tables[name])} THEN RAISE EXCEPTION 'Snapshot mismatch: {table}'; END IF; END $$;")
    out.extend([f"INSERT INTO dia_gioi.active_dataset(singleton,dataset_id) VALUES (true,'{version}') ON CONFLICT (singleton) DO UPDATE SET dataset_id=EXCLUDED.dataset_id;", "COMMIT;"])
    return "\n".join(out) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    sql = render()
    path = ROOT.parent / "db/45-dia-gioi-du-lieu.sql"
    if args.check:
        require(path.read_bytes() == sql.encode("utf-8"), "Generated SQL differs: run snapshot.py")
    else:
        path.write_text(sql, encoding="utf-8")
    version, meta, tables = load()
    print(json.dumps({"dataset_id": version, "built": meta["built"], "rows": {k: len(v) for k, v in tables.items()}}, ensure_ascii=False))


if __name__ == "__main__":
    main()
