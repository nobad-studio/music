"""Personal NOBAD Music gateway. Bind only to loopback by default."""
import os, hashlib, secrets, sqlite3, json, math, uuid
from pathlib import Path
from contextlib import contextmanager
from concurrent.futures import ThreadPoolExecutor
from flask import Flask, request, abort, jsonify
from audio import process, render
from library_sync import register_library_routes

app=Flask('aura')
app.config['MAX_CONTENT_LENGTH']=2*1024*1024
root=Path(os.environ.get('AURA_HOME',Path.home()/'.aura'))
media=Path(os.environ.get('AURA_MEDIA',root/'music')).resolve()
pool=ThreadPoolExecutor(max_workers=1)

@contextmanager
def db():
    root.mkdir(parents=True,exist_ok=True)
    con=sqlite3.connect(root/'gateway.sqlite',timeout=10)
    con.row_factory=sqlite3.Row
    try:
        with con:
            con.executescript("""
            CREATE TABLE IF NOT EXISTS devices(name TEXT PRIMARY KEY,digest BLOB UNIQUE);
            CREATE TABLE IF NOT EXISTS events(seq INTEGER PRIMARY KEY AUTOINCREMENT,eid TEXT UNIQUE,body TEXT);
            CREATE TABLE IF NOT EXISTS handoff(slot INTEGER PRIMARY KEY,body TEXT);
            CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY,kind TEXT,filename TEXT,state TEXT,result TEXT);
            CREATE TABLE IF NOT EXISTS library_replica(
                seq INTEGER PRIMARY KEY AUTOINCREMENT,
                entity TEXT UNIQUE NOT NULL,
                edited INTEGER NOT NULL,
                revision TEXT NOT NULL,
                body TEXT NOT NULL
            );
            """)
            yield con
    finally:con.close()

def issue(name):
    token=secrets.token_urlsafe(32)
    with db() as con:con.execute('INSERT OR REPLACE INTO devices VALUES(?,?)',(name,hashlib.sha256(token.encode()).digest()))
    return token

@app.before_request
def auth():
    auth=request.headers.get('Authorization','')
    if not auth.startswith('Bearer '):abort(401)
    with db() as con:
        if not con.execute('SELECT name FROM devices WHERE digest=?',(hashlib.sha256(auth[7:].encode()).digest(),)).fetchone():abort(401)
    if request.method=='POST' and (not request.is_json or not isinstance(request.json,dict)):abort(400)

register_library_routes(app, db, lambda: root)

@app.post('/sync')
def sync():
    data=request.json
    events=data.get('events',[])
    after=data.get('after',0)
    if not isinstance(after,int) or after<0 or not isinstance(events,list) or len(events)>500:abort(400)
    with db() as con:
        for e in events:
            if not isinstance(e,dict) or set(e)!={'event_id','source','timestamp','action','seconds_listened','context','artist','title'}:abort(400)
            if any(not isinstance(e[k],str) or len(e[k])>1024 for k in ('event_id','source','action','context','artist','title')):abort(400)
            if not isinstance(e['timestamp'],int) or not isinstance(e['seconds_listened'],(int,float)):abort(400)
            if not 0<=e['timestamp']<=253402300799999 or not math.isfinite(e['seconds_listened']) or e['seconds_listened']<0:abort(400)
            try:
                context=json.loads(e['context'])
                if not isinstance(context,dict):abort(400)
                if e['action'] in ('playlistAdd','playlistRemove'):
                    name=context.get('playlist')
                    if not isinstance(name,str) or not 1<=len(name)<=64 or name.strip()!=name or any(c in name for c in '\r\n'):abort(400)
                if 'hour' in context and (type(context['hour']) is not int or not 0<=context['hour']<24):abort(400)
            except (TypeError,ValueError):abort(400)
            if e['action'] not in {'start','played30','earlySkip','like','skip','undo','replay','playlistAdd','playlistRemove'}:abort(400)
            con.execute('INSERT OR IGNORE INTO events(eid,body) VALUES(?,?)',(e['event_id'],json.dumps(e)))
        rows=con.execute('SELECT * FROM events WHERE seq>? ORDER BY seq LIMIT 500',(after,)).fetchall()
    return jsonify(events=[json.loads(r['body']) for r in rows],cursor=rows[-1]['seq'] if rows else after)

@app.post('/handoff')
def handoff():
    data=request.json
    if set(data)!={'tracks','position'} or not isinstance(data['tracks'],list) or not 1<=len(data['tracks'])<=6 or not all(isinstance(t,str) and len(t)<=512 for t in data['tracks']) or not isinstance(data['position'],int) or data['position']<0:abort(400)
    with db() as con:con.execute('INSERT OR REPLACE INTO handoff VALUES(1,?)',(json.dumps(data),))
    return jsonify(ok=True)

@app.post('/resume')
def resume():
    with db() as con:row=con.execute('SELECT body FROM handoff WHERE slot=1').fetchone()
    return jsonify(json.loads(row[0]) if row else {'tracks':[],'position':0})

def worker(jid,path,kind,second=None,style="auto"):
    with db() as con:con.execute("UPDATE jobs SET state='running' WHERE id=?",(jid,))
    try:
        if kind=='mix':
            folder=media/'NOBAD Music Mixes'
            folder.mkdir(exist_ok=True)
            if not folder.resolve().is_relative_to(media):
                raise ValueError('Invalid output folder')
            output=folder/f'NOBAD-Music-{jid}.wav'
            stems=None
            if style=='stem-blend':
                stems=tuple((original.parent/'stems'/'htdemucs'/original.stem/filename).resolve()
                            for original,filename in ((path,'vocals.wav'),(second,'no_vocals.wav')))
                if not all(stem.is_relative_to(media) and stem.is_file() for stem in stems):
                    raise ValueError('Separate both tracks before rendering a stem blend')
            result=json.dumps({**render(path,second,output,style,stems),'file':output.relative_to(media).as_posix()})
        else:
            result=json.dumps(process(path,kind))
        state='done'
    except Exception as e:
        result=json.dumps({'error':str(e) if isinstance(e,ValueError) else type(e).__name__});state='failed'
    with db() as con:con.execute('UPDATE jobs SET state=?,result=? WHERE id=?',(state,result,jid))

@app.post('/jobs')
def jobs():
    data=request.json
    if 'id' in data:
        with db() as con:row=con.execute('SELECT state,result FROM jobs WHERE id=?',(data['id'],)).fetchone()
        if not row:abort(404)
        return jsonify(state=row['state'],result=json.loads(row['result'] or '{}'))
    kind=data.get('kind')
    if kind not in ('analyze','transcribe','stems','align','romanize','translate','clap','mix'):abort(400)
    def media_file(value):
        if not isinstance(value,str):abort(400)
        path=(media/value).resolve()
        if not path.is_relative_to(media) or not path.is_file() or path.suffix.lower() not in {'.wav','.flac','.mp3','.m4a','.ogg','.opus','.aac'}:abort(400)
        return path
    path=media_file(data.get('file'))
    second=media_file(data.get('second')) if kind=='mix' else None
    style=data.get('style','auto')
    if style not in ('auto','crossfade','bass-swap','filter-sweep','echo-out','loop-drop','stem-blend'):abort(400)
    jid=uuid.uuid4().hex
    with db() as con:
        if con.execute("SELECT count(*) FROM jobs WHERE state IN ('queued','running')").fetchone()[0]>=12:abort(429)
        con.execute("INSERT INTO jobs VALUES(?,?,?,'queued',NULL)",(jid,kind,path.name))
    pool.submit(worker,jid,path,kind,second,style)
    return jsonify(id=jid)

if __name__=='__main__':
    import sys
    if len(sys.argv)==3 and sys.argv[1]=='pair':
        print(issue(sys.argv[2]))
    elif len(sys.argv)==3 and sys.argv[1]=='revoke':
        with db() as con:con.execute('DELETE FROM devices WHERE name=?',(sys.argv[2],))
    else:
        with db() as con:con.execute("UPDATE jobs SET state='failed' WHERE state IN ('running','queued')")
        app.run(host='127.0.0.1',port=8781,debug=False)

