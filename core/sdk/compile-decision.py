#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Compile the documented restricted DMN decision table to a hashed JSON artifact."""
import argparse
import hashlib
import json
import re
from pathlib import Path
import xml.etree.ElementTree as ET

NS = {'d': 'https://www.omg.org/spec/DMN/20191111/MODEL/'}


def compile_table(raw):
    if len(raw) > 65536 or b'<!' in raw.replace(b'<!--', b''):
        raise ValueError('DMN size or XML declaration not permitted')
    root = ET.fromstring(raw)
    tables = root.findall('.//d:decisionTable', NS)
    if len(tables) != 1 or tables[0].get('hitPolicy', 'UNIQUE') != 'FIRST':
        raise ValueError('Expected one FIRST decision table')
    table = tables[0]
    inputs = [x.findtext('d:inputExpression/d:text', namespaces=NS) for x in table.findall('d:input', NS)]
    outputs = table.findall('d:output', NS)
    if inputs != ['action', 'role'] or len(outputs) != 1 or outputs[0].get('typeRef') != 'boolean':
        raise ValueError('Only action, role -> boolean is supported')
    rules = []
    for row in table.findall('d:rule', NS):
        entries = [x.findtext('d:text', namespaces=NS) or '' for x in row.findall('d:inputEntry', NS)]
        out = [x.findtext('d:text', namespaces=NS) for x in row.findall('d:outputEntry', NS)]
        if len(entries) != 2 or not all(re.fullmatch(r'"[a-z][a-z0-9_-]{0,62}"', x) for x in entries) or out not in (['true'], ['false']):
            raise ValueError('Only quoted literals and boolean output are supported')
        rules.append(dict(action=entries[0][1:-1], role=entries[1][1:-1], allow=out == ['true']))
    if not rules or len(rules) > 100:
        raise ValueError('Invalid rule count')
    return {'sha256': hashlib.sha256(raw).hexdigest(), 'rules': rules}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('file', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    output = args.file.with_suffix('.json')
    text = json.dumps(compile_table(args.file.read_bytes()), indent=2) + '\n'
    if args.check:
        if output.read_text() != text:
            raise SystemExit('Stale compiled decision')
    else:
        output.write_text(text)


if __name__ == '__main__':
    main()
