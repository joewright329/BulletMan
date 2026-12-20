import json,math,random,sys
random.seed(3)
EYE=1.6
def load(m):
    d=json.load(open(f'/tmp/grids/{m}.json'))
    return d
def inside(px,pz,poly):
    c=False;n=len(poly)
    for i in range(n):
        x1,z1=poly[i][0],poly[i][2];x2,z2=poly[(i+1)%n][0],poly[(i+1)%n][2]
        if (z1>pz)!=(z2>pz) and px<(x2-x1)*(pz-z1)/(z2-z1+1e-9)+x1:c=not c
    return c
res={}
for m in sys.argv[1:]:
    d=load(m);x0,z0,st,nx,nz=d['x0'],d['z0'],d['step'],d['nx'],d['nz']
    top=d['top'];low=d['low']
    def T(ix,iz): return top[iz*nx+ix]
    def L(ix,iz): return low[iz*nx+ix]
    def idx(x,z): return int(round((x-x0)/st)),int(round((z-z0)/st))
    # reachable ground cells
    ok=set()
    for P in d['nav']:
        if not P['ok']:continue
        p=P['p'];xs=[v[0] for v in p];zs=[v[2] for v in p];y=sum(v[1] for v in p)/len(p)
        for ix in range(max(0,int((min(xs)-x0)/st)),min(nx,int((max(xs)-x0)/st)+2)):
            for iz in range(max(0,int((min(zs)-z0)/st)),min(nz,int((max(zs)-z0)/st)+2)):
                x=x0+ix*st;z=z0+iz*st
                if inside(x,z,p) and abs(T(ix,iz)-y)<0.6: ok.add((ix,iz))
    okl=list(ok)
    mk=d['marks']
    items=[w['at'] for w in mk['weapons']]+[w['at'] for w in mk['powerups']]+[w['at'] for w in mk.get('equipment',[])]
    avoid=items+mk['spawns']+[f for f in mk['flags']]+[l['from'] for l in mk['launchers']]+[l['to'] for l in mk['launchers']]
    # sample points
    pts=random.sample(okl,min(450,len(okl)))
    def los(a,b):
        ax,az=a;bx,bz=b
        ya=T(ax,az)+EYE;yb=T(bx,bz)+EYE
        n=int(max(abs(bx-ax),abs(bz-az)))
        for k in range(1,n):
            t=k/n;ix=int(round(ax+(bx-ax)*t));iz=int(round(az+(bz-az)*t))
            if T(ix,iz)>ya+(yb-ya)*t: return False
        return True
    lines=[]
    for i in range(len(pts)):
        for j in range(i+1,len(pts)):
            a=pts[i];b=pts[j]
            dd=math.hypot(a[0]-b[0],a[1]-b[1])*st
            if dd>35 and los(a,b): lines.append((a,b))
    print(m,'cells',len(ok),'long lines',len(lines),file=sys.stderr)
    # candidates
    def solid_near(ix,iz,r):
        R=int(r/st)
        for ox in range(-R,R+1):
            for oz in range(-R,R+1):
                jx,jz=ix+ox,iz+oz
                if 0<=jx<nx and 0<=jz<nz and T(jx,jz)>T(ix,iz)+0.7: return True
        return False
    def flat(ix,iz,r):
        R=int(r/st);y=T(ix,iz)
        for ox in range(-R,R+1):
            for oz in range(-R,R+1):
                if (ix+ox,iz+oz) not in ok or abs(T(ix+ox,iz+oz)-y)>0.6: return False
        return True
    cands=[]
    for (ix,iz) in okl:
        if ix%2 or iz%2: continue
        x=x0+ix*st;z=z0+iz*st;y=T(ix,iz)
        if any(math.hypot(x-p[0],z-p[2])<5.0 and abs(y-p[1])<3 for p in avoid): continue
        if not flat(ix,iz,2.0): continue
        if solid_near(ix,iz,3.0): continue
        cands.append((ix,iz))
    print(m,'cands',len(cands),file=sys.stderr)
    alive=lines[:]
    picks=[]
    N=int(sys.argv[0:1] and 16)
    for it in range(16):
        best=None;bs=0;bl=None
        for c in cands:
            cx,cz=x0+c[0]*st,z0+c[1]*st
            if any(math.hypot(cx-p[0],cz-p[2])<10 for p in picks): continue
            hit=[]
            for (a,b) in alive:
                ax,az=x0+a[0]*st,z0+a[1]*st;bx,bz=x0+b[0]*st,z0+b[1]*st
                vx,vz=bx-ax,bz-az;L2=vx*vx+vz*vz
                t=((cx-ax)*vx+(cz-az)*vz)/L2
                if t<0.08 or t>0.92: continue
                px,pz=ax+vx*t,az+vz*t
                if math.hypot(cx-px,cz-pz)<1.4: hit.append((a,b))
            if len(hit)>bs: bs=len(hit);best=c;bl=hit
        if not best or bs<3: break
        cx,cz=x0+best[0]*st,z0+best[1]*st
        # yaw: face the mean line direction (wide side across it)
        sx=sum(math.cos(2*math.atan2(z0+b[1]*st-(z0+a[1]*st),x0+b[0]*st-(x0+a[0]*st))) for a,b in bl)
        sz=sum(math.sin(2*math.atan2(z0+b[1]*st-(z0+a[1]*st),x0+b[0]*st-(x0+a[0]*st))) for a,b in bl)
        ang=math.atan2(sz,sx)/2   # mean line direction (radians, x-z plane)
        picks.append((cx,cz,T(*best),ang,bs))
        alive=[l for l in alive if l not in set(bl)]
    print(m,'blocked',len(lines)-len(alive),'of',len(lines),file=sys.stderr)
    res[m]=[[round(p[0],1),round(p[2],2),round(p[1],1),round(math.degrees(p[3])),p[4]] for p in picks]
json.dump(res,open('/home/user/mm/cover/picks.json','w'))
for m,v in res.items(): print(m,v)
