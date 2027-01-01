"""Compare the same saved instants, with equivalent-volume cutoffs."""
import csv
from pathlib import Path
from collections import defaultdict,Counter
def read(folder,scale):
    table=defaultdict(list)
    balance=list(csv.DictReader(open(folder/'balance.csv')))
    for r in csv.DictReader(open(folder/'regions.csv')):
        table[int(r['frame']),r['threshold']].append(r)
    for threshold in ('1.32','1.42','1.52'):
        counts=[]
        splits=[]
        for i in range(len(balance)):
            rows=table[i,threshold]
            counts.append(len(rows))
            parents=Counter(r['parent'] for r in rows if int(r['parent'])>0 and 2*int(r['overlap'])>=int(r['cells']))
            splits.extend(i for n in parents.values() if n>=2)
        print(folder,threshold,'peak',max(counts),'events',len(splits),splits)
    print('max residuals', [max(abs(float(r[k]))/scale for r in balance) for k in ('massResidual','energyResidual','momentumResidual','speciesResidual')])
    return balance
if __name__=='__main__':
    ref=read(Path('../prism'),1)
    new=read(Path('.'),1)
    assert len(new)==len(ref)==180
    assert all(float(a['time'])==float(b['time']) for a,b in zip(new,ref))
    print('normalized fuel',float(ref[0]['fuel']),float(new[0]['fuel']))
    print('last',new[-1]['cfl'])


    metrics=list(csv.DictReader(open('amr.csv')))
    assert len(metrics)==len(new)
    active=[int(row['active']) for row in metrics]
    assert all(int(row['created'])-int(row['dropped'])==n for n,row in zip(active,metrics))
    print('peak',max(active),'first full',active.index(14000),'mean after ignition',sum(active[18:])/162)
    print('worst synchronization',max(float(row['maxMismatch']) for row in metrics))
    print('last',metrics[-1])
    for gas,sub in zip(new,metrics):
        assert abs(float(gas['emitted'])-float(gas['absorbed'])-float(gas['radiated'])-float(gas['pending']))<8e-6
        for key,local in [('burned','fineBurn'),('emitted','fineEmit'),('absorbed','fineAbsorb')]:
            assert 0<=float(sub[local])<=float(gas[key])+1.e-7
    print('max radiation residual',max(abs(float(g['emitted'])-float(g['absorbed'])-float(g['radiated'])-float(g['pending'])) for g in new))
    print('percent on children', [100*float(metrics[-1][b])/float(new[-1][a]) for a,b in [('burned','fineBurn'),('emitted','fineEmit'),('absorbed','fineAbsorb')]])
    import base64
    with open('fine.js') as f:
        next(f)
        for frame,n in enumerate(active):
            data=base64.b64decode(next(f).split("'")[1],validate=True)
            assert len(data)==43*n
            keys=set(); varied=[0,0]
            for j in range(0,len(data),43):
                x,y,z=data[j:j+3]
                assert x<112 and y<80 and z<88
                keys.add((x,y,z))
                for k in range(2):
                    column=data[j+5+k:j+43:5]
                    assert len(column)==8
                    if max(column)-min(column)>=4:varied[k]+=1
            if frame in (45,60,78,92,102,140): print(frame,"8-bit range >=4 for reaction and heat",varied,n)
            assert len(keys)==n
        assert next(f).strip()=='];'

    for g in new:
        assert abs(sum(float(g[k]) for k in ('directHeat','onceHeat','multiHeat'))-float(g['absorbed']))<8e-6
    print('heat by order (%)', [100*float(new[-1][key])/float(new[-1]['absorbed']) for key in ('directHeat','onceHeat','multiHeat')])
    for k in ['emitted','absorbed','radiated','peakT','burned']:
        print(k,[(i,ref[i][k],new[i][k]) for i in (60,78,102,179)])

    rows=list(csv.DictReader(open('bands.csv')))
    assert len(rows)==540
    for i,entry in enumerate(new):
        bands=rows[3*i:3*i+3]
        assert [int(r['nm']) for r in bands]==[650,550,450]
        assert all(int(r['frame'])==i for r in bands)
        for k,g in [('emitted','emitted'),('absorbed','absorbed'),('out','radiated'),('pending','pending')]:
            assert abs(sum(float(r[k]) for r in bands)-float(entry[g]))<8e-6
    for r in rows[-3:]:
        print(r['nm'],'absorbed fraction',float(r['absorbed'])/float(r['emitted']))
    print('max residuals by band and vector',max(abs(float(r['energyError'])) for r in rows),max(float(r['vectorError']) for r in rows))
    print('sum of magnitudes, peak step dv',r['impulseL1'],r['peakDv'])

    carbon=list(csv.DictReader(open('carbon.csv')))
    assert len(carbon)==180
    for r in carbon:
        assert abs(float(r['formed'])-float(r['oxidized'])+float(r['boundary'])-float(r['remaining']))<8e-6
    print('largest soot residual',max(abs(float(r['residual'])) for r in carbon))
    print('peak',max(carbon,key=lambda r:float(r['remaining'])))
    print('final',carbon[-1])
