# Tones a 4K Meshy gun repaint to sit with the old paint (Joe 2026-12-21: repaints too bright).
#   python3 tools/gun_tone.py new.glb old.glb out.glb [--own-mr] [--dark=0.8]
# New colour map: luminance histogram matched to the old map (same tonal range, keeps the
# 4K detail), shiny blotches baked into the paint capped, then darkened in linear light.
# Keeps the OLD metal/roughness map unless --own-mr. Then pack with tools/gun_textures.mjs.
import json,struct,io,sys
import numpy as np
from PIL import Image
def load(f):
    b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return b,json.loads(b[20:20+n]),20+n+8
def tex(b,j,bin0,key):
    m=j['materials'][0]; ti={'col':m['pbrMetallicRoughness']['baseColorTexture']['index'],'mr':m['pbrMetallicRoughness']['metallicRoughnessTexture']['index']}[key]
    t=j['textures'][ti]; src=t.get('source',t.get('extensions',{}).get('EXT_texture_webp',{}).get('source'))
    bv=j['bufferViews'][j['images'][src]['bufferView']]; o=bin0+bv.get('byteOffset',0)
    return src, Image.open(io.BytesIO(b[o:o+bv['byteLength']])).convert('RGB')
args=[a for a in sys.argv[1:] if not a.startswith('--')]
dark=float(next((a[7:] for a in sys.argv if a.startswith('--dark=')),'0.9'))
nb,nj,n0=load(args[0]); ob,oj,o0=load(args[1])
_,oc=tex(ob,oj,o0,'col'); ci,nc=tex(nb,nj,n0,'col'); mi,_=tex(nb,nj,n0,'mr'); _,omr=tex(ob,oj,o0,'mr')
a=np.asarray(nc,dtype=np.float32)/255.0; o=np.asarray(oc.resize((1024,1024)),dtype=np.float32)/255.0
L=lambda x:x[...,0]*.2126+x[...,1]*.7152+x[...,2]*.0722
la=L(a); lo=L(o).ravel()
# histogram match luminance: map new luminance quantiles onto old ones
q=np.linspace(0,1,1025); src_q=np.quantile(la[::4,::4],q); dst_q=np.quantile(lo,q)
src_q=np.maximum.accumulate(src_q+np.arange(1025)*1e-7)
lt=np.interp(la,src_q,dst_q)
ratio=np.where(la>1e-4, lt/np.maximum(la,1e-4), 1.0)[...,None]
a=np.clip(a*ratio,0,1)
# baked-in shine blobs: cap luminance at 1.25x a wide local average
from PIL import ImageFilter
l2=L(a); sm=np.asarray(Image.fromarray((l2*255).astype(np.uint8)).resize((512,512)).filter(ImageFilter.GaussianBlur(6)).resize(l2.shape[::-1],Image.BILINEAR),dtype=np.float32)/255.0
cap=np.maximum(sm*1.25,0.04); r2=np.minimum(1.0,cap/np.maximum(l2,1e-4))[...,None]; a=a*r2
a=np.clip(((a**2.2)*dark)**(1/2.2),0,1)
img=Image.fromarray((a*255+0.5).astype(np.uint8))
imgs={ci:img} if "--own-mr" in sys.argv else {ci:img, mi:omr}
bin_=bytearray(); data=nb[n0:]
for i,bv in enumerate(nj['bufferViews']):
    chunk=data[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']]
    idx=[k for k,im in enumerate(nj['images']) if im['bufferView']==i]
    if idx and idx[0] in imgs:
        buf=io.BytesIO(); imgs[idx[0]].save(buf,'PNG'); chunk=buf.getvalue(); nj['images'][idx[0]]['mimeType']='image/png'
    while len(bin_)%4: bin_.append(0)
    bv['byteOffset']=len(bin_); bv['byteLength']=len(chunk); bin_+=chunk
while len(bin_)%4: bin_.append(0)
nj['buffers'][0]['byteLength']=len(bin_)
js=json.dumps(nj).encode()
while len(js)%4: js+=b' '
open(args[2],'wb').write(b'glTF'+struct.pack('<II',2,12+8+len(js)+8+len(bin_))+struct.pack('<I',len(js))+b'JSON'+js+struct.pack('<I',len(bin_))+b'BIN\0'+bytes(bin_))
print('ok mean old %.3f new %.3f'%(lo.mean(), L(a).mean()))
