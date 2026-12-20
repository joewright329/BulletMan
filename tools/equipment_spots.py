# Dev helper: picks equipment spots per map from tools/map_grid.gd JSON in /tmp/grids/<map>.json
# (godot --headless --path . res://tools/map_grid.tscn -- --map=X --out=/tmp/grids/X.json), prints them
# and writes /tmp/eqpick/spots.json for scripts/equipment_spots.gd. KITS: which items each map has.
import json, math, sys
KITS = {
 "desert": ["bubble","cover","jammer","cover"], "underwater": ["regen","flare","drainer"],
 "space": ["bubble","drainer","jammer"], "rainforest": ["cover","flare","regen","flare"],
 "antarctica": ["bubble","cover","jammer","bubble"], "steel_mill": ["drainer","regen","flare"],
 "data_centre": ["flare","jammer","drainer"], "mine": ["regen","flare","bubble"],
 "wet_market": ["jammer","cover","drainer"], "haunted_house": ["flare","drainer","regen"],
 "office": ["cover","jammer","bubble"], "beach": ["bubble","cover","regen","cover"],
 "casino": ["flare","bubble","jammer"],
}
def inside(px,pz,poly):
    c=False; n=len(poly)
    for i in range(n):
        x1,z1=poly[i][0],poly[i][2]; x2,z2=poly[(i+1)%n][0],poly[(i+1)%n][2]
        if (z1>pz)!=(z2>pz) and px < (x2-x1)*(pz-z1)/(z2-z1+1e-9)+x1: c=not c
    return c
out={}
for m in KITS:
    d=json.load(open(f'/tmp/grids/{m}.json'))
    cells={}  # (ix,iz) -> list of y
    for P in d['nav']:
        if not P['ok']: continue
        p=P['p']; xs=[v[0] for v in p]; zs=[v[2] for v in p]
        for ix in range(math.floor(min(xs)), math.ceil(max(xs))+1):
            for iz in range(math.floor(min(zs)), math.ceil(max(zs))+1):
                if inside(ix,iz,p):
                    y=sum(v[1] for v in p)/len(p)
                    cells.setdefault((ix,iz),[]).append(y)
    mk=d['marks']
    items=[w['at'] for w in mk['weapons']]+[w['at'] for w in mk['powerups']]
    spawns=mk['spawns']; flags=mk['flags']
    lau=[l['from'] for l in mk['launchers']]+[l['to'] for l in mk['launchers']]
    allpts=items+spawns
    cx=sum(p[0] for p in allpts)/len(allpts); cz=sum(p[2] for p in allpts)/len(allpts)
    xs=[p[0] for p in allpts]; zs=[p[2] for p in allpts]
    ground=min(p[1] for p in spawns)
    ds=sorted(math.hypot(p[0]-cx,p[2]-cz) for p in items)
    RMAX=ds[int(len(ds)*0.8)]
    def near(a,pts,r,dy=2.5):
        return any(math.hypot(a[0]-p[0],a[2]-p[2])<r and abs(a[1]-p[1])<dy for p in pts)
    for R in (2,1):
     cands=[]
     for (ix,iz),ys in cells.items():
         for y in ys:
             ok=True
             for ox in range(-R,R+1):
                 for oz in range(-R,R+1):
                     if ox*ox+oz*oz>R*R: continue
                     yy=cells.get((ix+ox,iz+oz))
                     if not yy or min(abs(v-y) for v in yy)>0.35: ok=False
             if not ok: continue
             a=(ix,y,iz)
             if near(a,items,5) or near(a,spawns,4) or near(a,flags,4) or near(a,lau,3.5): continue
             if math.hypot(ix-cx,iz-cz)>RMAX: continue
             cands.append(a)
     if len(cands)>=40: break
    kit=KITS[m]; n=len(kit)
    chosen=[]
    GAP=[6]
    def ok_line(c):
        for q in chosen:
            if abs(c[0]-q[0])<GAP[0] or abs(c[2]-q[2])<GAP[0]: return False
        return True
    high=[c for c in cands if c[1]>ground+2.0]
    if high:
        chosen.append(min(high,key=lambda c: math.hypot(c[0]-cx,c[2]-cz)))
    while len(chosen)<n:
        best=None;bs=-1e9
        for c in cands:
            if c in chosen or not ok_line(c): continue
            dmin=min([math.hypot(c[0]-q[0],c[2]-q[2])+abs(c[1]-q[1])*2 for q in chosen] or [99])
            dmin-= 0.55*math.hypot(c[0]-cx,c[2]-cz)   # stay in play
            if not chosen: dmin=-math.hypot(c[0]-cx,c[2]-cz)
            if dmin>bs: bs=dmin;best=c
        if best is None:
            if GAP[0]>3: GAP[0]-=1; continue
            break
        chosen.append(best)
    out[m]=[[c[0],round(c[1],2),c[2],k] for c,k in zip(chosen,kit)]
    print(m,len(cands),'high',len(high),out[m])
json.dump(out,open('/tmp/eqpick/spots.json','w') if __import__('os').makedirs('/tmp/eqpick',exist_ok=True) is None else None)
