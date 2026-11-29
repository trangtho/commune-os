# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import random
import unittest
from reliability import merge_groups, scenario_value, bounded_parquet

class ReliabilityTests(unittest.TestCase):
    def test_weighted_average(self):
        groups={}
        merge_groups(groups,[('temperature',2,10,20,30)])
        merge_groups(groups,[('temperature',1,40,40,40)])
        self.assertEqual(groups['temperature'],(3,10,40,70))
    def test_groups_independent(self):
        groups={}
        merge_groups(groups,[('water',1,1,1,1),('temperature',1,25,25,25)])
        self.assertEqual(len(groups),2)
    def test_bad_aggregate(self):
        for row in [('water',0,0,0,0),('water',1,0,1,float('nan'))]:
            with self.assertRaises(ValueError): merge_groups({},[row])
    def test_scenario(self):
        cfg={'normal_value':25,'threshold':35}; r=random.Random(42)
        self.assertEqual(scenario_value(cfg,0,'scenario',r,(-40,100)),25)
        self.assertGreater(scenario_value(cfg,3,'scenario',r,(-40,100)),35)
        self.assertEqual(scenario_value(cfg,6,'scenario',r,(-40,100)),25)
    def test_reproducibility(self):
        cfg={'normal_value':99,'threshold':100}
        def seq():
            r=random.Random(42)
            return [scenario_value(cfg,i,'stress',r,(0,100)) for i in range(20)]
        self.assertEqual(seq(),seq()); self.assertTrue(all(0<=v<=100 for v in seq()))
    def test_reject_oversized_archive_before_decode(self):
        class Metadata: num_rows=5001; num_row_groups=1
        class File: metadata=Metadata()
        class PQ:
            @staticmethod
            def ParquetFile(_): return File()
        with self.assertRaises(ValueError): bounded_parquet(b'fake',PQ,None)

if __name__=='__main__':unittest.main()
