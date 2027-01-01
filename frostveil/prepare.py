import json,re,struct
from pathlib import Path
s=Path('../iceimpact/impact.js').read_text()
a,b=s.split('],powder=')
tracks=json.loads(re.sub(r',\s*([}\]])',r'\1',re.sub(r'(id|birth|end|start|origin|cells|track):',r'"\1":',a.split('=')[1]+']')))
dust=json.loads(re.sub(r',\s*]',']',b.strip().rstrip(';')))
print(len(dust),min(p[0] for p in dust),max(p[0] for p in dust))
with open('sources.bin','wb') as out:
    for i in range(285):
        items=[]
        for p in dust:
            age=i-p[0]
            k=2+3*age
            if age<0 or k+5>=len(p):continue
            items.append([*p[k:k+3],*[p[l+3]-p[l] for l in range(k,k+3)],(1-age/58)**2*(.42+.21*p[1]),0])
        for body in tracks:
            if not body['start']<=i<body['end']-1:continue
            k=4*(i-body['birth'])
            t=body['track']
            items.append([*t[k:k+3],*[t[l+4]-t[l] for l in range(k,k+3)],min(3,len(body['cells'])**.5*.22),1])
        out.write(struct.pack('<I',len(items)))
        for rec in items:out.write(struct.pack('<8f',*rec))
