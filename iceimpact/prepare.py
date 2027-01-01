import re,json,math
from pathlib import Path
s=Path('../icespall/pieces.js').read_text().split('=',1)[1].strip().rstrip(';')
s=re.sub(r'(polys|origin|axis|start|track):',r'"\1":',s)
blocks=json.loads(re.sub(r',\s*([}\]])',r'\1',s))
assert len(blocks)==54
def prepare():
    with open('input.dat','w') as f:
     for b in blocks:
        t=b['start']*4
        a=b['track'][t:t+4]
        c=b['track'][t+4:t+8]
        v=[round((y-x)*100,6) for x,y in zip(a,c)]
        v[1]+=.04905
        print(b['start'],*b['axis'],*v,len(b['polys']),file=f)
        edges={}
        neighbors=[[] for _ in b['polys']]
        for k,poly in enumerate(b['polys']):
            v=list(zip(poly[::2],poly[1::2]))
            for u,w in zip(v,v[1:]+v[:1]):
                e=tuple(sorted((u,w)))
                if e in edges:
                    neighbors[k].append(edges[e]);neighbors[edges[e]].append(k)
                edges[e]=k
        for k,poly in enumerate(b['polys']):
            p=list(zip(poly[::2],poly[1::2]))
            area=x=y=0
            for (u,w),(i,j) in zip(p,p[1:]+p[:1]):
                cross=u*j-i*w
                area+=cross;x+=(u+i)*cross;y+=(w+j)*cross
            print(x/(3*area),y/(3*area),area/2,len(neighbors[k]),*neighbors[k],file=f)

if __name__=='__main__':prepare()
