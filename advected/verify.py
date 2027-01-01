from pathlib import Path
import csv, subprocess, base64, hashlib

def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()

for name in ('balance.csv','carbon.csv','cloud.js','fine.js','light.js','embers.js','spectrum.js'):
    reference=Path('../soot')/name
    if not reference.exists():
        print('missing optional reference',name)
        continue
    assert digest(Path(name))==digest(reference),name
    print('identical',name)
frames=list(csv.DictReader(open('motion.csv')))
assert len(frames)==180
assert all(float(f['maxTravel'])==0 for f in frames[:18])
for key in ['maxSpeed','maxTravel','active','rmsCells','clippedComponents']:
    peak=max(frames,key=lambda f:float(f[key]))
    print(key,peak[key],peak['frame'])
for lo,hi in [(18,88),(88,180),(18,180)]:
    pick=frames[lo:hi]
    n=sum(int(f['samples']) for f in pick)
    print(lo,hi,n,*(round((sum(float(f[k]) for f in pick)/n)**.5,5) for k in ('staticSSE','flowSSE')))
with open('motion.js') as f:
    next(f)
    size=0
    for frame in frames:
        data=base64.b64decode(next(f).split("'")[1],validate=True)
        size+=len(data)
        i=0
        while i<len(data):
            z,y,lo,hi=data[i:i+4]
            assert z<88 and y<80 and lo<=hi<112
            i+=4+3*(hi-lo+1)
        assert i==len(data)
    assert next(f).strip()=='];'
print('packed',size,'dense',180*112*80*88*3)
for name in ['advected.mp4','compare.mp4']:
    info=subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries','stream=width,height,nb_read_frames,r_frame_rate','-of','csv=p=0',name]).strip()
    assert info==b'1280,720,30/1,108',info
    print(name,info.decode())
