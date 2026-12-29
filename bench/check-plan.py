from pathlib import Path
import json, csv, math, itertools, re, sys
from collections import Counter
root=Path(__file__).resolve().parents[1]
D=json.loads((root/'mission.json').read_text())
posts,road,fin=(D['map'][n] for n in ['posts','roadES','fin'])
pace=D['timing']['scheduleSecNode']
slots=D['convoy']['slotOffsetsM']
assert all(b[0]>a[0] for a,b in zip(pace,pace[1:]))
assert D['timing']['uplinkExclusiveTick']==pace[-1][0]*D['timing']['tickHz']
assert D['timing']['sendExclusiveTick']==210*D['timing']['tickHz']
assert sum(D['convoy']['occupants'].values())==10
assert [sum(p['days'][n] for p in D['phases']) for n in range(2)]==[20,33]
print('Straight 3D trail distances in metres:',*[round(math.dist(posts[i],posts[j]),2) for i,j in zip('SAB','ABC')])
# Simulate the map's held slots and the straight sight segment against its rock box.
def intersect(p,q):
    near,far=0.0,1.0
    for v,w,(lo,hi) in zip(p,q,[fin['east'],fin['south'],(-10,fin['topM'])]):
        if math.isclose(v,w):
            if not lo<=v<=hi:return False
            continue
        a,b=sorted([(lo-v)/(w-v),(hi-v)/(w-v)])
        near=max(near,a);far=min(far,b)
    return near<=far
for order in D['convoy']['variants']:
    assert Counter(order)==Counter(list(D['convoy']['occupants']))
    for node,tag,target in itertools.product((2,4),('A','B'),('R1','R2')):
        p,q=road[node-1:node+1];t=slots[order.index(target)]/math.dist(p,q)
        assert 0<=t<=1
        end=[(1-t)*i+t*j for i,j in zip(q,p)]+[2.0]
        src=posts[tag][:];src[-1]+=1.6
        hit=intersect(src,end)
        assert hit==(node==4 and tag=='A'),(order,node,tag,target,hit)
print('16 sightline cases passed: west clear at A/B, east blocked from A and clear from B.')
measured=Path(root/'bench/RESULT.txt').read_text()
assert 'SW_CHECK PASS=true' in measured
for mode in ('scan','track','inspect'):
    vfov=D['lens']['vfovDeg'][mode]
    pixels=D['budgets']['GTX1650']['height']*D['convoy']['relay']['coreWidthM']/(700*math.tan(math.radians(vfov)/2))
    observed=float(re.search(r'vfov='+re.escape(str(float(vfov)))+r' width_at_1080=([0-9.]+)',measured).group(1))
    assert abs(observed-pixels)<0.02
    print(f'{mode}: {observed:.2f} px vs analytic {pixels:.2f} px')
with (root/'assets.csv').open(encoding='utf-8') as f: rows=list(csv.DictReader(f))
assert len(rows)==len({r['ID'] for r in rows})==15
assert len([r for r in rows if r['Source URL']])==9
print('Asset IDs, schedule, seat totals and phase estimates agree.')