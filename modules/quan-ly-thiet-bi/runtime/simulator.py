# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import argparse, json, os, random, time, uuid
from datetime import datetime, timezone, timedelta
from threading import Event
import paho.mqtt.client as mqtt
import psycopg
from psycopg.rows import dict_row
from model import DEVICES,event,topic


def main():
    p=argparse.ArgumentParser()
    p.add_argument('mode',choices=['normal','incident','backfill','manual','duplicate','probe','scenario','stress'],default='normal',nargs='?')
    p.add_argument('--count',type=int,default=100); p.add_argument('--device',choices=DEVICES,default='TEMP-001')
    p.add_argument('--seed',type=int,default=42); p.add_argument('--interval',type=float,default=0.1); p.add_argument('--event-id',type=uuid.UUID); p.add_argument('--value',type=float); p.add_argument('--days',type=int,default=8)
    a=p.parse_args(); ready=Event()
    if not 1<=a.count<=10000 or not 1<=a.days<=365: p.error('count 1..10000; days 1..365')
    if a.mode=='manual' and a.value is None: p.error('--value required')
    if not 0.05<=a.interval<=60: p.error('interval 0.05..60 seconds')
    rng=random.Random(a.seed)
    c=mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    c.username_pw_set('simulator',os.environ['IOT_SIM_PASSWORD'])
    def connected(client,userdata,flags,reason,properties):
        if not reason.is_failure: ready.set()
    c.on_connect=connected
    c.connect(os.getenv('MQTT_HOST','mqtt'),1883); c.loop_start()
    try:
        if not ready.wait(10): raise RuntimeError('MQTT connection unavailable')
        dest=topic(os.environ['IOT_TENANT'])
        def send(e):
            info=c.publish(dest,json.dumps(e,allow_nan=False),qos=1); info.wait_for_publish(15)
            if not info.is_published(): raise RuntimeError('MQTT publish timeout')
        if a.mode=='normal':
            due={}
            while True:
                with psycopg.connect(host='db',dbname=os.environ['POSTGRES_DB'],user='communeos_iot_sim',password=os.environ['IOT_SIM_DB_PASSWORD'],connect_timeout=5,row_factory=dict_row) as conn:
                    configs=conn.execute('SELECT * FROM quan_ly_thiet_bi.simulator_config()').fetchall()
                for cfg in configs:
                    d=cfg['device_id']; tick=time.monotonic()
                    if tick<due.get(d,0): continue
                    value=cfg['manual_value'] if cfg['manual_value'] is not None else cfg['normal_value']*random.uniform(.95,1.05)
                    from model import RANGES
                    lo,hi=RANGES[cfg['kind']]; value=min(hi,max(lo,value))
                    send(event(d,round(value,3),kind=cfg['kind'])); due[d]=tick+cfg['interval_seconds']
                due={k:v for k,v in due.items() if k in {x['device_id'] for x in configs}}
                time.sleep(1)
        elif a.mode in ('scenario','stress'):
            with psycopg.connect(host='db',dbname=os.environ['POSTGRES_DB'],user='communeos_iot_sim',password=os.environ['IOT_SIM_DB_PASSWORD'],connect_timeout=5,row_factory=dict_row) as conn:
                configs=conn.execute('SELECT * FROM quan_ly_thiet_bi.simulator_config()').fetchall()
            if not configs: raise RuntimeError('No enabled virtual devices')
            from model import RANGES
            from reliability import scenario_value
            started=time.monotonic()
            for i in range(a.count):
                cfg=configs[i%len(configs)]; value=scenario_value(cfg,i//len(configs),a.mode,rng,RANGES[cfg['kind']])
                send(event(cfg['device_id'],value,kind=cfg['kind'])); time.sleep(a.interval)
            print(json.dumps({'mode':a.mode,'sent':a.count,'devices':len(configs),'seed':a.seed,'elapsed_seconds':round(time.monotonic()-started,3)}))
        elif a.mode=='backfill':
            for i in range(a.count): send(event(a.device,at=datetime.now(timezone.utc)-timedelta(days=a.days,seconds=i)))
        elif a.mode=='probe':
            e=event(a.device,at=datetime.now(timezone.utc)-timedelta(days=a.days)); e['eventId']=str(a.event_id or uuid.uuid4()); send(e); print(e['eventId'])
        elif a.mode=='duplicate':
            e=event(a.device); send(e); send(e)
        else: send(event(a.device,a.value if a.mode=='manual' else DEVICES[a.device][2]))
    finally: c.disconnect(); c.loop_stop()

if __name__=='__main__': main()
