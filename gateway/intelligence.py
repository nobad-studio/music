"""Optional offline intelligence jobs. Model downloads are never started here."""
from difflib import SequenceMatcher
from pathlib import Path
import os
import re
import numpy as np

def stamp(seconds):
    centis=max(0,round(seconds*100))
    return f'{centis//6000:02d}:{centis//100%60:02d}.{centis%100:02d}'

def align(plain, words):
    # Match supplied words against acoustic transcript anchors. Interpolate only
    # inside the same song. Reject weak or unrelated text.
    def normal(t):
        return re.sub(r'[\W_]','',t.casefold())
    lines=[line.split() for line in plain.splitlines() if line.strip()]
    tokens=[w for line in lines for w in line]
    if not words or not tokens or len(tokens)>5000:raise ValueError('Missing or excessive lyrics')
    matcher=SequenceMatcher(None,[normal(w) for w in tokens],
                           [normal(w[0]) for w in words],autojunk=False)
    anchors=[(a+i,words[b+i][1]) for a,b,n in matcher.get_matching_blocks() for i in range(n)]
    if len(anchors)<max(3,.55*len(tokens)):raise ValueError('Weak match')
    times=np.interp(np.arange(len(tokens)),*zip(*anchors))
    output=[]
    start=0
    for line in lines:
        output.append('['+stamp(times[start])+']'+' '.join(
            '<'+stamp(times[start+i])+'>'+w for i,w in enumerate(line)))
        start+=len(line)
    return '\n'.join(output)

def words_for(path,translate=False):
    from faster_whisper import WhisperModel
    engine=WhisperModel(os.getenv('AURA_WHISPER','base'),device='cpu',compute_type='int8',
                        local_files_only=True,cpu_threads=3)
    segments,_=engine.transcribe(str(path),word_timestamps=True,
                                 task='translate' if translate else 'transcribe')
    return [[(w.word,w.start) for w in s.words] for s in segments if s.words]

def lyric_windows(plain, approximate, duration):
    lines=[line for line in plain.splitlines() if line.strip()]
    stamps=[int(m)*60+float(s) for m,s in re.findall(r'^\[(\d+):(\d+\.\d+)\]',approximate,re.MULTILINE)]
    if not stamps or len(stamps)!=len(lines):
        raise ValueError('Cannot derive alignment windows')
    windows=[]
    for index,(text,start) in enumerate(zip(lines,stamps)):
        end=stamps[index+1]+.5 if index+1<len(stamps) else start+10
        beginning=max(0.,start-.7)
        end=min(duration,max(start+1,end))
        if beginning<end:
            windows.append({'text':text,'start':beginning,'end':end})
    return windows

def whisperx_align(path,plain,approximate,model,language):
    import whisperx
    from audio import decode, SR
    audio=np.array(decode(path),copy=True)
    windows=lyric_windows(plain,approximate,len(audio)/SR)
    aligner,metadata=whisperx.load_align_model(language_code=language,device='cpu',
                                               model_name=str(model),model_cache_only=True)
    result=whisperx.align(windows,aligner,metadata,audio,'cpu')
    words=[(w['word'],w['start']) for w in result.get('word_segments',[])
           if isinstance(w.get('start'),(float,int)) and isinstance(w.get('word'),str)]
    return align(plain,words)

def lyrics_job(path,kind):
    path=Path(path)
    engine=kind
    if kind=='romanize':
        from text_unidecode import unidecode
        text=unidecode(path.with_suffix('.lrc').read_text(encoding='utf-8-sig'))
    else:
        groups=words_for(path,kind=='translate')
        if kind=='align':
            plain=path.with_suffix('.txt').read_text(encoding='utf-8-sig')
            text=align(plain,[entry for line in groups for entry in line])
            engine='whisper-anchors'
            if configured:=os.getenv('AURA_WHISPERX_MODEL'):
                model=Path(configured)
                if not (model.is_dir() and (model/'config.json').is_file()):
                    raise ValueError('AURA_WHISPERX_MODEL must point to a local Wav2Vec2 model folder')
                text=whisperx_align(path,plain,text,model,os.getenv('AURA_WHISPERX_LANGUAGE','en'))
                engine='whisperx'
        else:
            text='\n'.join('['+stamp(group[0][1])+']'+''.join('<'+stamp(t)+'>'+w for w,t in group) for group in groups)
    if not text:raise ValueError('No text')
    dest=path.with_suffix('.lrc' if kind=='transcribe' else '.'+kind+'.lrc')
    if not dest.exists():
        with dest.open('x',encoding='utf-8') as f:f.write(text)
    return {'text':text,'lines':len(text.splitlines()),'engine':engine}

def clap(path,decode):
    import torch
    from transformers import ClapModel, ClapProcessor
    model_id=os.getenv('AURA_CLAP','laion/clap-htsat-unfused')
    model=ClapModel.from_pretrained(model_id,local_files_only=True).eval()
    encoder=ClapProcessor.from_pretrained(model_id,local_files_only=True)
    torch.set_num_threads(3)
    audio=decode(path,48000)
    length=480000
    starts=np.linspace(0,max(0,len(audio)-length),4,dtype=int)
    embeddings=[]
    with torch.inference_mode():
        for start in starts:
            batch=encoder(audio=audio[start:start+length],sampling_rate=48000,return_tensors='pt')
            output=model.get_audio_features(**batch)
            feature=getattr(output,'pooler_output',output)
            embeddings.append(feature.detach().cpu().numpy().reshape(-1))
    mean=np.mean(embeddings,axis=0)
    return {'clap':(mean/max(1e-8,np.linalg.norm(mean))).round(6).tolist()}

