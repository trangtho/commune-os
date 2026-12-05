# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import unittest
from pathlib import Path
from process_model import edges_for, screen

ROOT = Path(__file__).resolve().parents[2]


class ModelTests(unittest.TestCase):
    def test_real_iot_model(self):
        file = ROOT / 'modules/quan-ly-thiet-bi/bpmn/quan-ly-thiet-bi.bpmn20.xml'
        states, edges = edges_for(file, 'quan-ly-thiet-bi-duyet')
        self.assertIn(('submitted', 'acknowledged'), edges)
        result = screen([['submitted', 'acknowledged'], ['submitted', 'approved']], states, edges)
        self.assertEqual(result['checked_edges'], 2)
        self.assertEqual(result['unexpected_count'], 1)

    def test_unknown_does_not_bridge(self):
        result = screen([['a', 'audit', 'b']], {'a', 'b'}, {('a', 'b')})
        self.assertEqual(result['checked_edges'], 0)
        self.assertEqual(result['unknown_actions'], 1)

    def test_bad_trace(self):
        with self.assertRaises(ValueError):
            screen(['not-a-list'], {'a'}, set())
