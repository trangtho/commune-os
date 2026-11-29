# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Trusted demo worker. MQTT ingestion, verified Parquet archive, fixed DuckDB queries."""
import hashlib, io, json, os, sys, time, uuid, urllib.request, urllib.parse
from datetime import datetime, timezone, timedelta
from threading import Event, Thread
import boto3
from botocore.config import Config
from botocore.exceptions import ClientError
import duckdb, pyarrow as pa, pyarrow.parquet as pq
import psycopg
from psycopg.rows import dict_row
import paho.mqtt.client as mqtt
from prometheus_client import Counter, Gauge, Histogram, start_http_server
from model import validate,topic
from reliability import merge_groups, bounded_parquet

TENANT=os.environ['IOT_TENANT']; TOPIC=topic(TENANT)
BUCKET='communeos-iot-archive'; SCHEMA='quan_ly_thiet_bi'
HOT_DAYS=int(os.getenv('IOT_HOT_DAYS','7')); BATCH=int(os.getenv('IOT_ARCHIVE_BATCH','1000'))
if not 1<=HOT_DAYS<=365 or not 1<=BATCH<=5000: raise ValueError('invalid archive policy')
EVENTS=Counter('communeos_iot_events','Ingestion results',['result'])
LATENCY=Histogram('communeos_iot_ingest_seconds','Database processing time')
ARCHIVES=Counter('communeos_archive_jobs','Archive outcomes',['result'])
ARCHIVED=Counter('communeos_archive_rows','Rows moved to cold storage')
HOT=Gauge('communeos_iot_hot_rows','Rows in hot telemetry'); COLD=Gauge('communeos_iot_cold_rows','Rows in committed archives')
MQTT=Gauge('communeos_iot_mqtt_connected','MQTT connection state')
WORKFLOW=Counter('communeos_iot_workflow_sync','Workflow sync attempts',['result'])

def db():
    return psycopg.connect(host='db',dbname=os.environ['POSTGRES_DB'],user='communeos_iot',password=os.environ['IOT_DB_PASSWORD'],connect_timeout=5,row_factory=dict_row,options='-c statement_timeout=30000 -c lock_timeout=5000')

def tenant(c):
    t=c.execute(f'SELECT {SCHEMA}.worker_tenant() AS id').fetchone()['id']
    if t is None: raise RuntimeError('Tenant or module disabled')
    return t

def storage():
    return boto3.client('s3',endpoint_url='http://iot-cold-storage:8333',aws_access_key_id=os.environ['S3_ACCESS_KEY'],aws_secret_access_key=os.environ['S3_SECRET_KEY'],region_name='us-east-1',config=Config(s3={'addressing_style':'path'},connect_timeout=5,read_timeout=15,retries={'max_attempts':2}))

def ensure_bucket(s):
    try: s.head_bucket(Bucket=BUCKET)
    except ClientError as e:
        if e.response['ResponseMetadata']['HTTPStatusCode']!=404: raise
        try: s.create_bucket(Bucket=BUCKET)
        except ClientError as e:
            if e.response['Error']['Code'] not in ('BucketAlreadyOwnedByYou','BucketAlreadyExists'): raise


def read_object(s,key,digest):
    response=s.get_object(Bucket=BUCKET,Key=key)
    try:
        payload=response['Body'].read(32*1024*1024+1)
    finally: response['Body'].close()
    if len(payload)>32*1024*1024 or hashlib.sha256(payload).hexdigest()!=digest: raise ValueError('archive integrity failure')
    return bounded_parquet(payload, pq, pa)


def archive():
    """Durable batch claim. Re-use the same object key after interruption.
    Only the owner-defined commit RPC can delete the exact expired event IDs.
    """
    job=None
    with db() as c:
        t=tenant(c)
        if not c.execute('SELECT pg_try_advisory_lock(hashtext(%s)) AS locked',('iot-archive:'+str(t),)).fetchone()['locked']: return 0
        c.commit()
        try:
            job=c.execute(f'SELECT {SCHEMA}.claim_archive(%s) AS job',(BATCH,)).fetchone()['job']
            c.commit()
            if not job: return 0
            ids=[uuid.UUID(i) for i in job['event_ids']]
            rows=c.execute(f'''SELECT event_id::text AS event_id,device_id,kind,value,measured_at,received_at FROM {SCHEMA}.telemetry
                WHERE tenant_id=%s AND event_id=ANY(%s) ORDER BY measured_at,event_id''',(t,ids)).fetchall()
            c.commit()
            if len(rows)!=len(ids): raise RuntimeError('archive batch mismatch')
            table=pa.Table.from_pylist(rows)
            out=io.BytesIO(); pq.write_table(table,out,compression='zstd'); payload=out.getvalue()
            digest=hashlib.sha256(payload).hexdigest(); key=job["object_key"]
            storage_client=storage(); ensure_bucket(storage_client)
            storage_client.put_object(Bucket=BUCKET,Key=key,Body=payload,ContentType='application/vnd.apache.parquet')
            reread=read_object(storage_client,key,digest)
            if reread.num_rows!=len(rows) or not reread.equals(table): raise ValueError('archive row mismatch')
            deleted=c.execute(f'SELECT {SCHEMA}.commit_archive(%s,%s,%s) AS n',(uuid.UUID(job['id']),digest,len(rows))).fetchone()['n']
            c.commit()
        except Exception as error:
            c.rollback()
            if job:
                c.execute(f'SELECT {SCHEMA}.fail_archive(%s,%s)',(uuid.UUID(job['id']),type(error).__name__))
                c.commit()
            raise
    ARCHIVED.inc(deleted); ARCHIVES.labels('ok').inc(); return deleted

def counts():
    with db() as c:
        t=tenant(c)
        HOT.set(c.execute(f'SELECT count(*) AS n FROM {SCHEMA}.telemetry WHERE tenant_id=%s',(t,)).fetchone()['n'])
        COLD.set(c.execute(f'SELECT coalesce(sum(row_count),0) AS n FROM {SCHEMA}.archives WHERE tenant_id=%s',(t,)).fetchone()['n'])


def history(start=None,end=None):
    # Bounded fixed query, only committed manifests for configured tenant; no user-controlled SQL/paths.
    with db() as c:
        t=tenant(c)
        rows=c.execute(f'SELECT object_key,sha256,row_count FROM {SCHEMA}.archives WHERE tenant_id=%s AND (%s::timestamptz IS NULL OR max_time >= %s::timestamptz) AND (%s::timestamptz IS NULL OR min_time < %s::timestamptz) ORDER BY archived_at DESC LIMIT 21',(t,start,start,end,end)).fetchall()
        if len(rows)>20: raise ValueError('Query exceeds 20 archives; select a narrower date range')
    if not rows: return {'tenant':TENANT,'archives':0,'rows':0,'groups':[]}
    s=storage(); groups={}; scanned=0; deadline=time.monotonic()+120
    with duckdb.connect(':memory:',config={'enable_external_access':'false','threads':'2','memory_limit':'256MB'}) as con:
        for r in rows:
            if time.monotonic()>deadline: raise TimeoutError('history deadline exceeded')
            table=read_object(s,r['object_key'],r['sha256'])
            if table.num_rows!=r['row_count']: raise ValueError('catalog row count mismatch')
            scanned+=table.num_rows
            con.register('history',table)
            try:
                result=con.execute('SELECT kind,count(*),min(value),max(value),sum(value) FROM history WHERE (?::TIMESTAMPTZ IS NULL OR measured_at >= ?::TIMESTAMPTZ) AND (?::TIMESTAMPTZ IS NULL OR measured_at < ?::TIMESTAMPTZ) GROUP BY kind',[start,start,end,end]).fetchall()
                merge_groups(groups,result)
            finally: con.unregister('history')
            del table
        if time.monotonic()>deadline: raise TimeoutError('history deadline exceeded')
    result=[{'kind':k,'count':v[0],'min':v[1],'max':v[2],'avg':v[3]/v[0]} for k,v in sorted(groups.items())]
    return {'tenant':TENANT,'archives':len(rows),'rows':scanned,'scope':'matching committed archives (max 20)','start':start,'end':end,'matched_rows':sum(r['count'] for r in result),'groups':result}


def process_history():
    with db() as c:
        t=tenant(c)
        if not c.execute('SELECT pg_try_advisory_lock(hashtext(%s)) AS locked',('iot-history:'+str(t),)).fetchone()['locked']: return
        c.commit()
        job=c.execute(f'SELECT {SCHEMA}.claim_history() AS job').fetchone()['job']; c.commit()
        if not job: return
        try:
            result=history(job['start'],job['end'])
            c.execute(f'SELECT {SCHEMA}.finish_history(%s,%s::jsonb,NULL)',(uuid.UUID(job['id']),json.dumps(result,allow_nan=False)))
        except Exception as e:
            c.rollback()
            # Avoid logging object paths or credentials. Error type is sufficient for operators.
            c.execute(f'SELECT {SCHEMA}.finish_history(%s,NULL,%s)',(uuid.UUID(job['id']),type(e).__name__))
        c.commit()

def verify_event(event_id):
    event_id=uuid.UUID(event_id)
    with db() as c:
        t=tenant(c)
        hot=c.execute(f'SELECT count(*) AS n FROM {SCHEMA}.telemetry WHERE tenant_id=%s AND event_id=%s',(t,event_id)).fetchone()['n']
        rows=c.execute(f'SELECT * FROM {SCHEMA}.archive_for_event(%s)',(event_id,)).fetchall()
    cold=0
    if rows:
        s=storage()
        for r in rows:
            table=read_object(s,r['object_key'],r['sha256'])
            cold+=table.column('event_id').to_pylist().count(str(event_id))
    return {'event_id':str(event_id),'hot':hot,'cold':cold}


def verify_archives():
    """Operator-only sequential verification, no unbounded accumulation of Parquet tables."""
    with db() as c:
        t=tenant(c)
        rows=c.execute(f'SELECT object_key,sha256,row_count FROM {SCHEMA}.archives WHERE tenant_id=%s ORDER BY archived_at',(t,)).fetchall()
    n=0; store=storage()
    for r in rows:
        data=read_object(store,r['object_key'],r['sha256'])
        if data.num_rows!=r['row_count']: raise ValueError('archive catalog count mismatch')
        n+=data.num_rows
    return {'verified_archives':len(rows),'verified_rows':n}

def workflow_sync():
    # Optional dedicated DEMO staff account; use existing authenticated gateway, not Flowable admin API.
    username=os.getenv('IOT_WORKFLOW_USER',''); password=os.getenv('IOT_WORKFLOW_PASSWORD','')
    if not username or not password: return
    with db() as c:
        tenant(c)
        pending=c.execute(f'SELECT * FROM {SCHEMA}.claim_workflow_starts()').fetchall()
    if not pending: return
    with urllib.request.urlopen('http://identity:8080/realms/communeos/protocol/openid-connect/token',urllib.parse.urlencode({'grant_type':'password','client_id':'commune-app','username':username,'password':password}).encode(),timeout=8) as r: token=json.load(r)['access_token']
    for i in pending:
        item_id=i['item_id']; ok=False; error=None
        req=urllib.request.Request('http://gateway:9080/workflow/quan-ly-thiet-bi/'+urllib.parse.quote(item_id,safe='')+'/actions',headers={'Authorization':'Bearer '+token})
        try:
            with urllib.request.urlopen(req,timeout=10) as r: result=json.load(r)
            ok=result.get('id')==item_id and bool(result.get('step')) and result.get('status')=='submitted'
            if not ok: error='NoActiveTask'
        except Exception as e: error=type(e).__name__
        with db() as c: c.execute(f'SELECT {SCHEMA}.finish_workflow_start(%s,%s,%s)',(item_id,ok,error))
        WORKFLOW.labels('ok' if ok else 'error').inc()


def periodic(stop, name, fn, period, on_error=None):
    while not stop.is_set():
        try: fn()
        except Exception as e:
            if on_error: on_error()
            print(name+':',type(e).__name__,flush=True)
        stop.wait(period)


def workflow_tick():
    with db() as conn: conn.execute(f'SELECT {SCHEMA}.check_offline()')
    workflow_sync()


def main():
    if len(sys.argv)>1:
        if sys.argv[1]=='hot-days':
            with db() as conn: print(conn.execute(f'SELECT {SCHEMA}.worker_hot_days() AS days').fetchone()['days'])
            return
        if sys.argv[1]=='verify-archives':
            print(json.dumps(verify_archives())); return
        if sys.argv[1]=='history' and len(sys.argv) in (2,4): print(json.dumps(history(*sys.argv[2:]),ensure_ascii=False)); return
        if sys.argv[1]=='verify-event' and len(sys.argv)==3: print(json.dumps(verify_event(sys.argv[2]))); return
        if sys.argv[1]=='archive': print(json.dumps({'archived_rows':archive()})); return
        raise ValueError('unknown command')
    start_http_server(9108)
    c=mqtt.Client(mqtt.CallbackAPIVersion.VERSION2,client_id='communeos-iot-ingest',clean_session=False,manual_ack=True)
    c.username_pw_set('ingestion',os.environ['IOT_INGEST_PASSWORD'])
    def connect(client,userdata,flags,reason,properties):
        MQTT.set(0)
        if not reason.is_failure: client.subscribe(TOPIC,qos=1)
    def subscribed(client,userdata,mid,reasons,properties):
        if reasons and all(not r.is_failure for r in reasons):
            try:
                with db() as conn: tenant(conn)
                MQTT.set(1)
            except Exception:
                os._exit(1)
    def disconnect(client,userdata,flags,reason,properties): MQTT.set(0)
    def message(client,userdata,msg):
        try:
            if msg.topic!=TOPIC or len(msg.payload)>4096: raise ValueError('invalid topic or size')
            args=validate(json.loads(msg.payload))
        except (ValueError,TypeError,AttributeError,KeyError,OverflowError):
            EVENTS.labels('invalid').inc(); client.ack(msg.mid,msg.qos); return
        try:
            with LATENCY.time(), db() as conn:
                result=conn.execute(f'SELECT {SCHEMA}.ingest(%s,%s,%s,%s,%s,%s) AS result',(TENANT,*args)).fetchone()['result']
            EVENTS.labels('duplicate' if result['duplicate'] else 'accepted').inc(); client.ack(msg.mid,msg.qos)
        except psycopg.errors.InvalidParameterValue:
            EVENTS.labels('invalid').inc(); client.ack(msg.mid,msg.qos)
        except psycopg.errors.InsufficientPrivilege:
            EVENTS.labels('disabled').inc(); client.ack(msg.mid,msg.qos)
        except Exception as e:
            # No ACK: reconnect causes broker redelivery for the persistent session. Exit for Docker restart.
            EVENTS.labels('error').inc(); print('Ingestion retry:',type(e).__name__,flush=True); os._exit(1)
    c.on_connect=connect; c.on_disconnect=disconnect; c.on_message=message; c.on_subscribe=subscribed
    c.connect_async('mqtt',1883); c.loop_start()
    # Separate bounded periodic loops: slow historical queries must not block archive or workflow.
    stop=Event()
    tasks=[('Workflow',workflow_tick,15,lambda:WORKFLOW.labels('error').inc()),('Archive',archive,15,lambda:ARCHIVES.labels('error').inc()),('History',process_history,5,None),('Counts',counts,15,lambda:(HOT.set(float('nan')),COLD.set(float('nan'))))]
    threads=[Thread(target=periodic,args=(stop,*task),daemon=True) for task in tasks]
    for thread in threads: thread.start()
    try:
        while True: time.sleep(1)
    finally: stop.set(); c.disconnect(); c.loop_stop()

if __name__=='__main__': main()
