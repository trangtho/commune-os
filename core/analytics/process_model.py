# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Offline screening of observed traces against a BPMN model (not token replay)."""
import argparse
import collections
import json
from pathlib import Path
import xml.etree.ElementTree as ET


def edges_for(path, process_key):
    ns = '{http://www.omg.org/spec/BPMN/20100524/MODEL}'
    models = [p for p in ET.parse(path).getroot().iter(ns + 'process') if p.get('id') == process_key]
    if len(models) != 1:
        raise ValueError('Expected exactly one selected BPMN process')
    model = models[0]
    nodes = {n.get('id'): n.tag.removeprefix(ns) for n in model if n.get('id')}
    states = {k for k, v in nodes.items() if v in ('userTask', 'endEvent')}
    if not states:
        raise ValueError('No observed states in process')
    graph = collections.defaultdict(set)
    for f in model.findall(ns + 'sequenceFlow'):
        src, dest = f.get('sourceRef'), f.get('targetRef')
        if src not in nodes or dest not in nodes:
            raise ValueError('Invalid sequence flow')
        graph[src].add(dest)
    allowed = set()
    # Ignore branch conditions; reachability through internal gateways/tasks only.
    for src in states:
        todo, seen = list(graph[src]), set()
        while todo:
            dest = todo.pop()
            if dest in states:
                allowed.add((src, dest))
            elif dest not in seen:
                seen.add(dest)
                todo.extend(graph[dest])
    return states, allowed


def screen(traces, states, allowed):
    counts = collections.Counter()
    unknown = 0
    for trace in traces:
        if not isinstance(trace, list) or any(not isinstance(s, str) for s in trace):
            raise ValueError('Each trace must be an ordered list of state IDs')
        # Unknown audit actions are NOT silently skipped to fabricate an edge.
        unknown += sum(s not in states for s in trace)
        for a, b in zip(trace, trace[1:]):
            if a in states and b in states:
                counts[a, b] += 1
    mismatches = [{'from': a, 'to': b, 'count': n} for (a, b), n in sorted(counts.items()) if (a, b) not in allowed]
    return {'traces': len(traces), 'checked_edges': sum(counts.values()), 'unknown_actions': unknown,
            'unexpected_edges': mismatches, 'unexpected_count': sum(r['count'] for r in mismatches),
            'method': 'Structural reachability only; no guard, parallel-token or version validation'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bpmn', type=Path)
    parser.add_argument('process_key')
    parser.add_argument('traces', type=Path, help='JSON array of ordered arrays; select matching process version first')
    args = parser.parse_args()
    if args.traces.stat().st_size > 5_000_000 or args.bpmn.stat().st_size > 2_000_000:
        parser.error('Input too large')
    traces = json.loads(args.traces.read_text(encoding='utf-8'))
    if not isinstance(traces, list):
        parser.error('Traces must be an array')
    print(json.dumps(screen(traces, *edges_for(args.bpmn, args.process_key)), ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
