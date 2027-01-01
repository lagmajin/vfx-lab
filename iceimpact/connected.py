from prepare import blocks
import json,re
data=open('impact.js').read().split('=')[1].split('],powder')[0]+']'
tracks=json.loads(re.sub(r',\s*([}\]])',r'\1',re.sub(r'(id|birth|end|start|origin|cells|track):',r'"\1":',data)))
def groups(t):
    ps=blocks[t['id']]['polys']
    edges={}; graph={j:set() for j in t['cells']}
    for j in graph:
        p=ps[j];poly=list(zip(p[::2],p[1::2]))
        for a,b in zip(poly,poly[1:]+poly[:1]):
            k=tuple(sorted([a,b]))
            if k in edges:
                graph[j].add(edges[k]);graph[edges[k]].add(j)
            edges[k]=j
    remain=set(graph);n=0
    while remain:
        work=[remain.pop()];n+=1
        while work:
            nb=graph[work.pop()] & remain
            work.extend(nb);remain-=nb
    return n
assert all(groups(t)==1 for t in tracks)
original={(i,j) for i,b in enumerate(blocks) for j in range(len(b['polys']))}
assert len(original)==3680
for frame in range(285):
    live=[t for t in tracks if t['birth']<=frame<t['end']]
    cells=[(t['id'],j) for t in live for j in t['cells']]
    assert len(cells)==len(original) and set(cells)==original
    assert all(len(t['track'])==4*(t['end']-t['birth']) for t in live)
print(len(tracks),'connected meshes;',len(live),'final fragments; 3680 distinct cells throughout')
