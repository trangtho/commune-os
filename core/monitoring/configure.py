# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Append only missing demo secrets. Never replace existing values or print secrets."""
from pathlib import Path
import os,secrets
p=Path('.env')
if not p.is_file(): raise SystemExit('Missing .env; configure main first.')
text=p.read_text(); keys={line.split('=',1)[0].strip() for line in text.splitlines() if '=' in line and not line.lstrip().startswith('#')}
values={k:secrets.token_hex(24) for k in ('GRAFANA_ADMIN_PASSWORD','MONITOR_DB_PASSWORD','IOT_DB_PASSWORD','IOT_SIM_PASSWORD','IOT_INGEST_PASSWORD','IOT_SIM_DB_PASSWORD','IOT_ARCHIVE_ACCESS_KEY','IOT_ARCHIVE_SECRET_KEY')}
values.update(IOT_TENANT='quan-ly-thiet-bi-thu',IOT_HOT_DAYS='7',IOT_ARCHIVE_BATCH='1000')
os.chmod(p,0o600)
missing={k:v for k,v in values.items() if k not in keys}
if missing:
    with p.open('a') as f:
        f.write('\n# Monitoring and simulated IT/OT (local demo)\n')
        for k,v in missing.items(): f.write(f'{k}={v}\n')
# Fail rather than silently use an existing blank/default password. Newly generated values are hex.
current={line.split('=',1)[0].strip():line.split('=',1)[1].strip().strip('\"\'') for line in p.read_text().splitlines() if '=' in line and not line.lstrip().startswith('#')}
weak=[k for k in ('GRAFANA_ADMIN_PASSWORD','MONITOR_DB_PASSWORD','IOT_DB_PASSWORD','IOT_SIM_PASSWORD','IOT_INGEST_PASSWORD','IOT_SIM_DB_PASSWORD','IOT_ARCHIVE_ACCESS_KEY','IOT_ARCHIVE_SECRET_KEY') if len(current.get(k,''))<32]
if weak: raise SystemExit('Existing secrets too short: '+', '.join(weak)+'; update privately in .env.')
print('Configured missing variables only. Keep .env private; review COMMUNEOS_MODULES and IOT_TENANT.')
