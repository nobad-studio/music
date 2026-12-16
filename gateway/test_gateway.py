import hashlib, unittest, tempfile, wave, time
from pathlib import Path
import numpy as np
import server, audio

class Gateway(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        server.root=server.media=Path(tmp.name)
        self.client=server.app.test_client()
        self.headers={'Authorization':'Bearer '+server.issue('test')}
    def post(self,op,body):
        return self.client.post('/'+op,headers=self.headers,json=body)
    def test_replay(self):
        self.assertEqual(self.client.post('/sync',json={}).status_code,401)
        e=dict(event_id='1',source='local',timestamp=0,action='like',seconds_listened=0,context='{}',artist='A',title='T')
        for i in range(2):
            r=self.post('sync',{'events':[e]})
            self.assertEqual(r.json['events'],[e])
        self.assertEqual(self.post('sync',{'after':r.json['cursor']}).json['events'],[])
        self.assertEqual(self.post('jobs',{'file':'../file.mp3','kind':'analyze'}).status_code,400)
        handoff={'tracks':['a|t'],'position':500}
        self.post('handoff',handoff)
        self.assertEqual(self.post('resume',{}).json,handoff)
        server.issue('test')
        self.assertEqual(self.post('resume',{}).status_code,401)
    def test_align(self):
        from intelligence import align,stamp,lyric_windows
        self.assertEqual(stamp(59.999),'01:00.00')
        line=align('first second\nthird fourth',[('first',1),('second',3),('third',4),('fourth',6)])
        self.assertIn('[00:04.00]',line)
        windows=lyric_windows('first second\nthird fourth',line,7)
        self.assertEqual(len(windows),2)
        self.assertAlmostEqual(windows[0]['end'],4.5)
        self.assertEqual(windows[-1]['end'],7)

        with self.assertRaises(ValueError):
            align('words do not match',[('something',1),('else',2)])
    def test_library_replication(self):
        other = {'Authorization': 'Bearer ' + server.issue('phone')}
        content = b'test audio bytes'
        digest = hashlib.sha256(content).hexdigest()
        url = '/library/blob/' + digest
        self.assertEqual(self.client.put(url, data=content).status_code, 401)
        self.assertEqual(self.client.put(url, data=b'wrong', headers=self.headers).status_code, 422)
        self.assertEqual(self.client.head(url, headers=other).status_code, 404)
        self.assertEqual(self.client.put(url, data=content, headers=self.headers).status_code, 201)
        self.assertEqual(self.client.put(url, data=content, headers=self.headers).status_code, 204)
        with self.client.head(url, headers=other) as response:
            self.assertEqual(response.content_length, len(content))
        response = self.client.get(url, headers=other)
        self.assertEqual(response.data, content)
        response.close()
        audio_row = dict(kind='audio', artist='A', title='T', edited=10,
                         revision='1'*64, sha256=digest, format='wav', name='track.wav', size=len(content))
        first_lyric = dict(kind='lyrics', artist='A', title='T', edited=10, revision='2'*64,
                           key='a|t', text='First line', offset=0, source='Sidecar')
        self.assertEqual(self.post('library/sync', {'changes':[audio_row, first_lyric]}).status_code, 200)
        response = self.client.post('/library/sync', headers=other, json={})
        self.assertEqual(response.json['changes'], [audio_row, first_lyric])
        cursor = response.json['cursor']
        tombstone = dict(first_lyric, text=None, revision='3'*64)
        self.assertEqual(self.client.post('/library/sync', headers=other, json={'changes':[tombstone]}).status_code, 200)
        self.assertEqual(self.post('library/sync', {'after':cursor,'changes':[first_lyric]}).json['changes'], [tombstone])
        self.assertEqual(self.post('library/sync', {'changes':[dict(audio_row, name='../invalid.wav')]}).status_code, 400)
    def test_audio(self):
        x=np.zeros(audio.SR*16,dtype='f')
        for i in range(0,len(x),8000):x[i:i+400]=np.sin(np.arange(400)*440*2*np.pi/audio.SR)
        a=server.root/'tone.wav'
        with wave.open(str(a),'wb') as f:
            f.setparams((1,2,audio.SR,0,'NONE',''));f.writeframes((x*28000).astype('<i2').tobytes())
        result=audio.process(a)
        self.assertAlmostEqual(result['bpm'],120,delta=3)
        self.assertEqual(len(result['embedding']),76)
        audio.render(a,a,server.root/'mix.wav')
        with wave.open(str(server.root/'mix.wav')) as f:
            self.assertGreater(f.getnframes(),44100*16)
            self.assertEqual(f.getnchannels(),2)
        for style in ('crossfade','filter-sweep','echo-out','loop-drop'):
            output=server.root/f'{style}.wav'
            self.assertEqual(audio.render(a,a,output,style)['style'],style)
            with wave.open(str(output)) as f:
                self.assertEqual(f.getnchannels(),2)
                self.assertTrue(np.abs(np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(int)).max()<32767)
        output=server.root/'stem-blend.wav'
        self.assertEqual(audio.render(a,a,output,'stem-blend',(a,a))['style'],'stem-blend')
        self.assertEqual(self.post('jobs',{'kind':'mix','file':'tone.wav','second':'../pretend.wav'}).status_code,400)
        job=self.post('jobs',{'kind':'mix','file':'tone.wav','second':'tone.wav','style':'echo-out'})
        self.assertEqual(job.status_code,200)
        until=time.monotonic()+20
        while time.monotonic()<until:
            result=self.post('jobs',{'id':job.json['id']}).json
            if result['state'] in ('done','failed'):
                break
            time.sleep(.1)
        self.assertEqual(result['state'],'done',result)
        self.assertEqual(result['result']['style'],'echo-out')
        self.assertTrue((server.media/result['result']['file']).is_file())

if __name__=='__main__':unittest.main()
