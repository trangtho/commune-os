# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import unittest
from datetime import datetime,timezone,timedelta
from model import event,validate,topic,DEVICES

class ModelTest(unittest.TestCase):
    def test_all_devices(self):
        for d in DEVICES:
            self.assertEqual(validate(event(d))[1],d)
    def test_type_mismatch(self):
        x=event('TEMP-001');x['kind']='humidity'
        with self.assertRaises(ValueError):validate(x)
    def test_no_client_tenant(self):
        x=event('TEMP-001');x['tenant']='other'
        with self.assertRaises(ValueError):validate(x)
    def test_reject_invalid_values(self):
        for v in (float('nan'),float('inf'),101,True,'25'):
            with self.assertRaises(ValueError):validate(event('TEMP-001',v))
    def test_reject_future(self):
        with self.assertRaises(ValueError):validate(event('TEMP-001',at=datetime.now(timezone.utc)+timedelta(minutes=3)))
    def test_old_backfill(self):
        validate(event('TEMP-001',at=datetime.now(timezone.utc)-timedelta(days=8)))
    def test_topic_acl(self):
        self.assertEqual(topic('xa-a'),'communeos/xa-a/telemetry')
        for t in ('#','xa/a','', 'xa+','xa a'):
            with self.assertRaises(ValueError):topic(t)
    def test_registered_dynamic_wire_shape(self):
        self.assertEqual(validate(event('TEMP-099',29,kind='temperature'))[1:4],('TEMP-099','temperature',29.0))
    def test_invalid_dynamic_identifier(self):
        with self.assertRaises(ValueError):validate(event('tenant/#',20,kind='temperature'))
    def test_invalid_kind(self):
        with self.assertRaises(ValueError):validate(event('CUSTOM-001',20,kind='fake'))
    def test_only_simulated(self):
        x=event('TEMP-001');x['simulated']=False
        with self.assertRaises(ValueError):validate(x)

if __name__=='__main__':unittest.main()
