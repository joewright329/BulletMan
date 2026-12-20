import json, math
from PIL import Image, ImageDraw, ImageFont
NAMES={"desert":"Desert Ruins","underwater":"Sunken Base","space":"Orbital Station","rainforest":"Jungle Temple","antarctica":"Polar Outpost","steel_mill":"Foundry","data_centre":"Server Farm","mine":"Deep Shaft","wet_market":"Lantern Market","haunted_house":"Hollow Manor","office":"Head Office","beach":"Sunny Lagoon","casino":"High Roller"}
COL={"bubble":(80,200,255),"regen":(90,255,110),"drainer":(200,90,255),"cover":(255,150,50),"flare":(255,255,200),"jammer":(255,215,60)}
LAB={"bubble":"Bubble","regen":"Regen","drainer":"Drainer","cover":"Cover","flare":"Flare","jammer":"Jammer"}
sp=json.load(open('/tmp/eqpick/spots.json'))
F=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',15)
FB=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',22)
tiles=[]
for m in NAMES:
    d=json.load(open(f'/tmp/grids/{m}.json'))
    nx,nz,st,x0,z0=d['nx'],d['nz'],d['step'],d['x0'],d['z0']
    S=460; sc=S/max(nx*st,nz*st)
    im=Image.new('RGB',(S,S+34),(25,25,28)); dr=ImageDraw.Draw(im)
    W=lambda x,z:((x-x0)*sc,(z-z0)*sc+34)
    top=d['top']
    for iz in range(0,nz,2):
        for ix in range(0,nx,2):
            h=top[iz*nx+ix]
            if h<-90: continue
            g=int(max(40,min(140,70+h*8)))
            x,y=W(x0+ix*st,z0+iz*st); dr.rectangle([x,y,x+2*st*sc,y+2*st*sc],fill=(g,g,g-5))
    for P in d['nav']:
        if P['ok']:
            pts=[W(v[0],v[2]) for v in P['p']]
            dr.polygon(pts,fill=(70,95,80))
    mk=d['marks']
    for s in mk['spawns']:
        x,y=W(s[0],s[2]); dr.ellipse([x-3,y-3,x+3,y+3],fill=(120,230,120))
    for w in mk['weapons']:
        x,y=W(w['at'][0],w['at'][2]); c=(255,70,60) if w['power'] else (230,150,60)
        dr.rectangle([x-4,y-4,x+4,y+4],fill=c)
    for w in mk['powerups']:
        x,y=W(w['at'][0],w['at'][2]); dr.polygon([(x,y-5),(x+5,y),(x,y+5),(x-5,y)],fill=(90,140,255))
    for x3,y3,z3,k in sp[m]:
        x,y=W(x3,z3); c=COL[k]
        dr.ellipse([x-9,y-9,x+9,y+9],fill=c,outline=(0,0,0),width=2)
        lab=LAB[k]+(" (upstairs)" if y3>2 else "")
        tw=dr.textlength(lab,font=F); tx=x+11 if x+11+tw<S-4 else x-11-tw
        dr.text((tx,y-9),lab,fill=c,font=F,stroke_width=3,stroke_fill=(0,0,0))
    dr.text((8,6),NAMES[m],fill='white',font=FB)
    tiles.append(im)
cols=4; rows=math.ceil(len(tiles)/cols)
sheet=Image.new('RGB',(cols*470,rows*504+60),(15,15,15))
dr=ImageDraw.Draw(sheet)
dr.text((10,14),"Equipment spots (big circles). Squares: weapons (red = power). Blue diamonds: power-ups. Green dots: spawns.",fill='white',font=FB)
for i,t in enumerate(tiles): sheet.paste(t,((i%cols)*470+5,(i//cols)*504+60))
sheet.save('/mnt/project-files/visuals/equipment/equipment-spots-v2.png')
print(sheet.size)
