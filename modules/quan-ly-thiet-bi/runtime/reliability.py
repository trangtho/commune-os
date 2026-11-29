# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Small bounded helpers shared by the simulator and archive runtime."""
import io
import math


def merge_groups(groups, rows):
    """Merge counts and sums, not averages; memory proportional to sensor kinds."""
    for kind,n,lo,hi,total in rows:
        if n<=0 or not all(math.isfinite(x) for x in (lo,hi,total)):
            raise ValueError('invalid aggregate')
        prev=groups.get(kind)
        groups[kind]=(n,lo,hi,total) if prev is None else (prev[0]+n,min(prev[1],lo),max(prev[2],hi),prev[3]+total)


def bounded_parquet(payload, pq, pa):
    # Before decoding: restrict rows, columns, declared decoded size and schema.
    f=pq.ParquetFile(io.BytesIO(payload))
    meta=f.metadata
    expected=['event_id','device_id','kind','value','measured_at','received_at']
    if not 1<=meta.num_rows<=5000 or f.schema_arrow.names!=expected or meta.num_row_groups>5000:
        raise ValueError('unexpected archive shape')
    if sum(meta.row_group(i).total_byte_size for i in range(meta.num_row_groups))>16*1024*1024:
        raise ValueError('archive decoded size exceeds budget')
    schema=f.schema_arrow
    if not all(pa.types.is_string(schema.field(k).type) for k in expected[:3]) or not pa.types.is_float64(schema.field('value').type) or not all(pa.types.is_timestamp(schema.field(k).type) and schema.field(k).type.tz for k in expected[4:]):
        raise ValueError('unexpected archive schema')
    table=f.read(use_threads=False)
    if table.nbytes>16*1024*1024 or table.num_rows!=meta.num_rows: raise ValueError('archive decoded size or row count mismatch')
    return table


def scenario_value(cfg, step, mode, rng, bounds):
    """Reproducible values; event IDs/timestamps remain unique and live."""
    lo,hi=bounds
    if mode=='scenario':
        # 3 cycles normal, 3 above threshold if representable, then recovery.
        value=cfg['threshold']+max((hi-lo)*.05,.01) if 3<=step%9<6 else cfg['normal_value']
    else: value=cfg['normal_value']*rng.uniform(.95,1.05)
    return round(min(hi,max(lo,value)),3)
