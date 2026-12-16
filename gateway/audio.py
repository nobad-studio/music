"""CPU batch tools for user-owned files. Never invoke a shell."""
from pathlib import Path
import json, subprocess, sys
import numpy as np

SR = 16000
def decode(path,rate=SR):
    return np.frombuffer(subprocess.check_output([
        'ffmpeg','-nostdin','-loglevel','error','-i',str(path),'-t','900',
        '-ac','1','-ar',str(rate),'-f','f32le','pipe:1'], timeout=120),dtype='<f4')

def analyze(x):
    if len(x)<SR*4 or np.max(np.abs(x)) < .0001:
        raise ValueError('Need four seconds of non-silent audio')
    # 10 ms hop for onset timing, bounded batches to limit RAM.
    hop=160
    frames=np.lib.stride_tricks.sliding_window_view(x,1024)[::hop]
    win=np.hanning(1024)
    features=[]
    for start in range(0,len(frames),1024):
        spec=np.abs(np.fft.rfft(frames[start:start+1024]*win))
        features.append(np.log1p(spec[:,1:]).reshape(-1,32,16).mean(axis=2))
    bands=np.vstack(features)
    flux=np.maximum(0,np.diff(bands,axis=0)).sum(axis=1)
    flux-=flux.mean()
    lags=np.arange(32,101)
    ac=np.array([np.dot(flux[:-i],flux[i:]) for i in lags])
    lag=int(lags[np.argmax(ac)])
    bpm=round(6000/lag,1)
    beat=int(np.argmax([flux[k::lag].sum() for k in range(lag)]))
    chroma=np.zeros(12)
    freq=np.fft.rfftfreq(8192,1/SR)
    mask=(freq>55)&(freq<2000)
    pc=np.rint(69+12*np.log2(freq[mask]/440)).astype(int)%12
    for k in range(0,len(x)-8192,8192):
        chroma+=np.bincount(pc,weights=np.abs(np.fft.rfft(x[k:k+8192]*np.hanning(8192)))[mask],minlength=12)
    profiles=[[6.35,2.23,3.48,2.33,4.38,4.09,2.52,5.19,2.39,3.66,2.29,2.88],
              [6.33,2.68,3.52,5.38,2.60,3.53,2.54,4.75,3.98,2.69,3.34,3.17]]
    _,mode,root=max((float(np.dot(chroma-chroma.mean(),np.roll(p,k))/np.std(p)),m,k)
                    for m,p in enumerate(profiles) for k in range(12))
    wheel=[[8,3,10,5,12,7,2,9,4,11,6,1],[5,12,7,2,9,4,11,6,1,8,3,10]]
    vec=np.concatenate([bands.mean(axis=0),bands.std(axis=0),chroma/(chroma.sum()+1e-9)])
    return dict(bpm=bpm,camelot=str(wheel[mode][root])+'BA'[mode],
                beat_ms=10*beat,phrase_ms=lag*160,
                energy=round(float(np.clip(np.sqrt(np.mean(x*x))*3+bpm/420,0,1)),3),
                peaks=[round(float(np.max(np.abs(part))),4) for part in np.array_split(x,96)],
                embedding=(vec/(np.linalg.norm(vec)+1e-9)).round(6).tolist())

def fingerprint(path):
    # fpcalc uses Chromaprint. Keep only the first 45 seconds and never send
    # fingerprints to an external service.
    try:
        result = subprocess.run(
            ['fpcalc','-raw','-json','-length','45',str(path)],
            capture_output=True, timeout=35, check=False,
        )
        values=json.loads(result.stdout).get('fingerprint')
        if isinstance(values,list) and 40<=len(values)<=600 and all(type(v) is int for v in values):
            return [v & 0xffffffff for v in values]
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return None

def process(path,kind='analyze'):
    path=Path(path)
    if kind=='analyze':
        data=analyze(decode(path))
        chroma=fingerprint(path)
        if chroma is not None:data['chromaprint']=chroma
        try:
            tags=json.loads(subprocess.check_output(['ffprobe','-loglevel','error','-show_entries','format_tags','-of','json',str(path)],timeout=20))['format']['tags']
            tags={k.lower():v for k,v in tags.items()}
            for k in ['artist','genre','title','isrc']:
                if tags.get(k):data[k]=tags[k]
            if tags.get('musicbrainz_trackid'):data['mbid']=tags['musicbrainz_trackid']
            if tags.get('lyrics') and not path.with_suffix('.lrc').exists():
                path.with_suffix('.lrc').write_text(tags['lyrics'],encoding='utf-8')
        except (OSError,KeyError,subprocess.SubprocessError):pass
        Path(str(path)+'.aura.json').write_text(json.dumps(data),encoding='utf-8')
        return data
    if kind=='stems':
        subprocess.run([sys.executable,'-m','demucs','-d','cpu','-n','htdemucs','--two-stems','vocals','-o',str(path.parent/'stems'),str(path)],check=True,timeout=7200)
        return {'stems':'stems'}
    if kind in ('transcribe','align','translate','romanize'):
        from intelligence import lyrics_job
        return lyrics_job(path,kind)
    if kind=='clap':
        from intelligence import clap
        return clap(path,decode)
    raise ValueError('Unsupported job')

def stereo(path, rate, tempo=1):
    command=['ffmpeg','-nostdin','-loglevel','error','-i',str(path),'-t','900']
    if abs(tempo-1)>.001:
        command+=['-af',f'atempo={tempo:.6f}']
    command+=['-ac','2','-ar',str(rate),'-f','f32le','pipe:1']
    return np.frombuffer(subprocess.check_output(command,timeout=180),dtype='<f4').reshape(-1,2)

def render(first,second,dest,style='auto',stems=None):
    import wave
    sr=44100
    x,y=(analyze(decode(p)) for p in (first,second))
    ratio=float(np.clip(x['bpm']/y['bpm'],.94,1.06))
    a,b=stereo(first,sr),stereo(second,sr,ratio)
    b=b[round(sr*y['beat_ms']/1000/ratio):]
    beat=max(1,round(60*sr/x['bpm']))
    phrase=beat*16
    start=round(x['beat_ms']*sr/1000)
    end=start+((len(a)-start)//phrase)*phrase
    if end<len(a)*.8:
        end=start+((len(a)-start)//beat)*beat
    count=min(16,(end//2)//beat,(len(b)//2)//beat)
    if count<2:raise ValueError('Tracks too short')
    n=count*beat
    if style=='auto':
        style='echo-out' if y['energy']<x['energy']-.14 else 'bass-swap' if abs(x['bpm']/y['bpm']-1)<.08 else 'filter-sweep'
    if style not in {'crossfade','bass-swap','filter-sweep','echo-out','loop-drop','stem-blend'}:
        raise ValueError('Unknown transition')
    progress=np.linspace(0,1,n,dtype=np.float32)[:,None]
    left,right=a[end-n:end].copy(),b[:n].copy()
    def low(chunk,window):
        # A centered box FIR implemented with a running sum for bounded CPU use.
        padded=np.pad(chunk,((window//2,window//2),(0,0)),mode='edge')
        total=np.vstack([np.zeros((1,2)),np.cumsum(padded,axis=0,dtype=np.float64)])
        return (total[window:]-total[:-window])/window
    if style=='stem-blend':
        if not stems:
            # Demucs defaults to stems/<model>/<filename without extension>.
            vocals=Path(first).parent/'stems'/'htdemucs'/Path(first).stem/'vocals.wav'
            backing=Path(second).parent/'stems'/'htdemucs'/Path(second).stem/'no_vocals.wav'
        else:
            vocals,backing=stems
        if not vocals.is_file() or not backing.is_file():
            raise ValueError('Separate both tracks before rendering a stem blend')
        vocal=stereo(vocals,sr)
        instrumental=stereo(backing,sr,ratio)
        start_second=round(sr*y['beat_ms']/1000/ratio)
        if len(vocal)<end or len(instrumental)<start_second+n:
            raise ValueError('Stem duration differs from the original track')
        # Fade to the outgoing vocal and introduce the incoming vocal near the end.
        vocal_weight=np.clip(progress*5,0,1)
        incoming_weight=np.clip((progress-.75)*4,0,1)
        left=left*(1-vocal_weight)+vocal[end-n:end]*vocal_weight
        right=instrumental[start_second:start_second+n]*(1-incoming_weight)+right*incoming_weight
    elif style=='bass-swap':
        swap=np.clip((progress-.4)*5,0,1)
        left-=low(left,201)*swap
        right-=low(right,201)*(1-swap)
    elif style=='filter-sweep':
        right+=(low(right,49)-right)*np.square(1-progress)
        left+=(low(left,101)-left)*np.square(progress)
    elif style=='echo-out':
        delay=beat//2
        for repeat in range(1,4):
            shift=delay*repeat
            left[shift:]+=left[:-shift].copy()*(.32**repeat)*progress[shift:]
    elif style=='loop-drop':
        # Stay on the beat grid and soften loop boundaries with a short ramp.
        loop=left[:beat].copy()
        ramp=min(96,beat//4)
        loop[:ramp]*=np.linspace(0,1,ramp)[:,None]
        loop[-ramp:]*=np.linspace(1,0,ramp)[:,None]
        left=np.tile(loop,(count,1))
        progress=np.clip((progress-.62)/.38,0,1)
    mix=left*np.cos(progress*np.pi/2)+right*np.sin(progress*np.pi/2)
    out=np.concatenate([a[:end-n],mix,b[n:]])
    out*=.98/max(1,np.abs(out).max())
    with Path(dest).open('xb') as handle, wave.open(handle,'wb') as f:
        f.setparams((2,2,sr,0,'NONE',''))
        f.writeframes((out*32767).astype('<i2').tobytes())
    return {'style':style,'tempo_ratio':ratio,'overlap_seconds':round(n/sr,2)}

if __name__=='__main__':
    if sys.argv[1]=='mix':render(*sys.argv[2:])
    else:
        for file in sys.argv[2:]:
            result=process(file,sys.argv[1])
            print(file,{k:v for k,v in result.items() if k not in ('embedding','text','clap','peaks','chromaprint')})


