# Desert Ruins sky: real-perspective high cloud over a graded dust-to-blue sky, one sun, photo mesas on the horizon.
import numpy as np, sys
from PIL import Image
from scipy.ndimage import map_coordinates, zoom
SRC,OUT=sys.argv[1],sys.argv[2]
W,H=4096,1144; HV=int(H*0.49)
rng=np.random.default_rng(12)
N=1024
def tile_noise(cells):
    g=rng.random((cells,cells)); g=np.pad(g,4,mode='wrap')
    y=np.arange(N)*cells/N+4
    yy,xx=np.meshgrid(y,y,indexing='ij'); return map_coordinates(g,[yy,xx],order=3)
def fbm(c0,octs,gain=.5):
    a=1;s=np.zeros((N,N));t=0
    for i in range(octs): s+=a*tile_noise(c0*2**i); t+=a; a*=gain
    return s/t
A=fbm(4,7,.55); B=fbm(3,5); C=fbm(5,7,.6)
def samp(T,x,y): return map_coordinates(T,[(y%1)*N,(x%1)*N],order=1,mode='grid-wrap')
u=(np.arange(W)+.5)/W; r=np.arange(HV)
e=1-r/HV                       # 1 zenith .. 0 horizon
el=e*np.pi/2
az=(u-.5)*2*np.pi              # atan2(d.x,-d.z)
AZ,EL=np.meshgrid(az,el)
dx=np.sin(AZ)*np.cos(EL); dz=-np.cos(AZ)*np.cos(EL); dy=np.sin(EL)
sun=np.array([-.44,.643,.627]); sun/=np.linalg.norm(sun)
cs=dx*sun[0]+dy*sun[1]+dz*sun[2]
def mix(a,b,t): return a+(b-a)*t[...,None]
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
c=lambda *v: np.array(v,float)/255
E2=np.sin(EL)
col=np.broadcast_to(c(30,72,132),(HV,W,3)).copy()
col=mix(col,np.broadcast_to(c(102,140,176),col.shape),(1-ss(.0,1.0,E2))**.8)
col=mix(col,np.broadcast_to(c(168,172,170),col.shape),(1-ss(0,.5,E2))*.8)
col=mix(col,np.broadcast_to(c(206,180,146),col.shape),(1-ss(0.02,.36,E2))*.95)
# clouds on a flat layer: they bunch up and shrink toward the horizon
k=1/(dy+.09); px=dx*k*.13; pz=dz*k*.13
def dens(px,pz):
    wx=samp(B,px*.7,pz*.7)-.5; wz=samp(B,px*.7+.4,pz*.7+.2)-.5
    s=samp(A,(px*.55+pz*.25)+wx*.22,(pz*1.5-px*.7)+wz*.22)     # long wind-drawn streaks
    d=samp(C,px*1.5+wx*.3+.3,pz*1.5+wz*.3)
    cover=samp(B,px*.45+.13,pz*.45+.61)
    return s*.62+d*.38+(cover-.5)*.55
D=dens(px,pz)
a=ss(.43,.72,D)
sh=dens(px+sun[0]*.012,pz+sun[2]*.012)
lit=np.clip(.62+(D-sh)*3.2+.28*ss(.3,1,cs),0,1.0)
cc=mix(np.broadcast_to(c(150,160,180),col.shape),np.broadcast_to(c(250,240,222),col.shape),lit)
fade=ss(.03,.2,E2)
cc=mix(np.broadcast_to(c(214,196,168),col.shape),cc,ss(.04,.35,E2))
col=mix(col,cc,a*.86*fade)
# sun: wide warm glow and a tight core
g=np.clip(cs,0,1)
col=mix(col,np.broadcast_to(c(255,236,204),col.shape),np.clip(.36*g**14+.5*g**90+.9*g**900,0,1))
# photo's mesas and ground below; mild grade
ph=np.asarray(Image.open(SRC).convert('RGB').resize((W,H),Image.LANCZOS)).astype(float)/255
al=1-ss(.05,.17,e); 
low=np.clip((ph-.5)*1.12+.44,0,1)
top=col*(1-al[:,None,None])+low[:HV]*al[:,None,None]
out=np.concatenate([top,low[HV:]],0)
out+=rng.normal(0,.002,out.shape)
Image.fromarray((np.clip(out,0,1)*255).astype('uint8')).save(OUT,quality=93)
