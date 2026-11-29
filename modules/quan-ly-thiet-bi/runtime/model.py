# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Shared wire contract for simulated devices. No I/O dependencies."""
import math
import re
import uuid
from datetime import datetime, timezone, timedelta

DEVICES = {'TEMP-001': ('temperature', 27.5, 40), 'HUM-001': ('humidity', 65, 90),
           'WATER-001': ('water', .8, 2), 'AIR-001': ('pm25', 20, 100)}
RANGES = {'temperature': (-40,100), 'humidity': (0,100), 'water': (0,10), 'pm25': (0,1000)}


def validate(data, now=None):
    now = now or datetime.now(timezone.utc)
    if not isinstance(data, dict) or set(data) != {'eventId','deviceId','kind','value','timestamp','simulated'}:
        raise ValueError('invalid shape')
    if data['simulated'] is not True or not isinstance(data['deviceId'],str) or not re.fullmatch(r'[A-Z0-9-]{1,48}',data['deviceId']):
        raise ValueError('unknown virtual device')
    if data['kind'] not in RANGES or (data['deviceId'] in DEVICES and DEVICES[data['deviceId']][0] != data['kind']):
        raise ValueError('device type mismatch')
    value = data['value']
    lo,hi = RANGES[data['kind']]
    if type(value) not in (int,float) or not math.isfinite(value) or not lo <= value <= hi:
        raise ValueError('invalid value')
    event = uuid.UUID(data['eventId'])
    measured = datetime.fromisoformat(data['timestamp'].replace('Z','+00:00'))
    if measured.tzinfo is None or measured > now + timedelta(minutes=2):
        raise ValueError('invalid timestamp')
    return event,data['deviceId'],data['kind'],float(value),measured


def event(device, value=None, at=None, kind=None):
    if kind is None: kind,normal,_ = DEVICES[device]
    else: normal=value
    return {'eventId':str(uuid.uuid4()),'deviceId':device,'kind':kind,
            'value':normal if value is None else value,'timestamp':(at or datetime.now(timezone.utc)).isoformat(), 'simulated':True}


def topic(tenant):
    if not re.fullmatch(r'[a-z0-9][a-z0-9-]{0,62}',tenant): raise ValueError('invalid tenant code')
    return f'communeos/{tenant}/telemetry'
