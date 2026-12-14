from PIL import Image,ImageDraw,ImageCms,ImageFont
from pathlib import Path
from math import sin,cos,radians
import re,sys
root=Path(__file__).resolve().parent
names=re.findall(r'`(DP_\w+\.png)`',next(root.glob('*Brief*.md')).read_text())
out=root/'PNG'
out.mkdir(exist_ok=True)
profile=ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()
S=4
white='#fff5dc'
amber='#ffb438'
grey='#929da7'
dim='#55606b'
def pts(p):return [(round(x*S),round(y*S)) for x,y in p]
def line(p,c,w):d.line(pts(p),c,round(w*S))
def box(x,y,w,h,c,r=2):d.rounded_rectangle(pts([(x,y),(x+w,y+h)]),r*S,c)
def ring(x,y,r,c,w):d.ellipse(pts([(x-r,y-r),(x+r,y+r)]),outline=c,width=w*S)
def fixture(x,y,k,c):
    box(x-8*k,y-21*k,16*k,5*k,grey)
    box(x-3*k,y-17*k,6*k,5*k,grey)
    box(x-7*k,y-13*k,14*k,12*k,grey,3)
    box(x-5*k,y-4*k,10*k,5*k,c)
def beam(x,y,dx,dy,w,c):
    length=(dx*dx+dy*dy)**.5
    rgb=bytes.fromhex(c[1:])
    def edge(t,s):
        a=s*(3+(w-3)*t)/length
        return x+t*dx+a*dy,y+t*dy-a*dx
    for j in range(64):
        a=j/64;b=(j+1)/64
        layerdraw.polygon(pts([edge(a,-1),edge(a,1),edge(b,1),edge(b,-1)]),(*rgb,round(244-142*a)))
    im.alpha_composite(layer)
    layerdraw.rectangle((0,0,1024,1024),fill=0)
def cal(key):
    pan=key.startswith('Pan')
    angle=radians(dict(FarL=-45,L=-28,Ctr=0,R=28,FarR=45)[key[3:]] if pan else 0)
    length=137 if pan else 56+28*['Low','LowMid','Mid','MidHigh','High'].index(key[4:])
    dx,dy=length*sin(angle),length*cos(angle)
    box(80,13,96,8,grey)
    beam(128,53,dx,dy,15,amber)
    fixture(128,53,1.85,amber)
    x,y=128+dx,53+dy
    ring(x,y,17,amber,4)
    for u,v in [(1,0),(-1,0),(0,1),(0,-1)]:line([(x+u*10,y+v*10),(x+u*25,y+v*25)],amber,4)
    box(x-3,y-3,6,6,amber,3)
def render(name):
    global im,d,layer,layerdraw
    im=Image.new('RGBA',(1024,1024))
    layer=im.copy()
    d=ImageDraw.Draw(im)
    layerdraw=ImageDraw.Draw(layer)
    args=name[3:-4].split('_')
    if args[0]=='Cal':cal(args[1])
    else:look(*args)
    im.resize((256,256),Image.Resampling.LANCZOS).save(out/name,icc_profile=profile)
def preview(files,fn,cols,size):
    sheet=Image.new('RGB',(cols*(size+4),((len(files)+cols-1)//cols)*(size+22)),'#101419')
    draw=ImageDraw.Draw(sheet)
    for i,f in enumerate(files):
        x=i%cols*(size+4);y=i//cols*(size+22)
        draw.rounded_rectangle((x,y,x+size,y+size),6,'#252b32')
        pic=Image.open(out/f).resize((size,size),Image.Resampling.LANCZOS)
        sheet.paste(pic,(x,y),pic)
        draw.text((x+size/2,y+size+8),f[3:-4].replace('Cal_','').replace('_Narrow',' N').replace('_Wide',' W'),font=ImageFont.truetype('arial.ttf',11),anchor='mm',fill='white')
    sheet.save(root/fn)

def look(key,level=None,width=None):
    wide=width=='Wide'
    L={'High':152,'Mid':111,'Low':70,None:96}[level]
    pitch=30
    shift=0
    base={'FarL':-44,'FarR':44,'Left':-28,'Right':28,'Ctr':0,'Home':0}
    if key in base:
        angle=radians(base[key])
        shift=-76*sin(angle)
        pitch=min(30,(222-2*abs(shift))/6)
    elif key in ['Split','OddEvenSplit']:pitch=20
    else:pitch=spacing(key)
    cx=128+shift
    box(cx-3*pitch-13,13,6*pitch+26,6,grey)
    for i in range(-3,4):
        x=cx+pitch*i
        if key in base:dx,dy=L*sin(angle),L*cos(angle)
        elif key in ['Split','OddEvenSplit']:
            sign=((i>0)-(i<0)) if key=='Split' else (-1 if i%2 else 1)
            a=radians(19*sign)
            dx,dy=L*sin(a),L*cos(a)
        else:dx,dy=pattern(key,i,L,wide,pitch)
        beam(x,36,dx,dy,6 if key in ('Xs','InvXs') else 8 if pitch<=21 else 11,white)
    for i in range(-3,4):fixture(cx+pitch*i,36,1,white)
    if level:
        for j,k in enumerate(['High','Mid','Low']):box(218,198+j*16,26,11,white if k==level else dim)
    if width:
        for s in (-1,1):line([(40+s*5,240),(40+s*(26 if wide else 11),205)],white,7)
def spacing(k):
    if k in ('FanOut','MirrorFan','Sunburst','Chevron'):return 18
    if k=='Scissor':return 20
    if k in ('Xs','InvXs'):return 28
    return 30
def pattern(k,i,L,wide,p):
    t=i/3
    sign=(i>0)-(i<0)
    if k in ('FanIn','InvertFan'):
        return -t*((100+L*.12) if k=='FanIn' else (117+L*.4)),L
    if k=='Cross':return -sign*.75*L,L
    if k in ('Xs','InvXs'):
        return (0 if i==3 else (1 if i%2 else -1)*(1 if k=='Xs' else -1)*21),L
    if k=='MirrorFan':return sign*(abs(i)-2)*(56 if wide else 32)*L/152,L
    if k=='Scissor':return -abs(t)*(50 if wide else 29)*L/152,L
    if k=='FanOut':return t*(57 if wide else 33)*L/152,L
    return tilt(k,t,i,L,wide)

def tilt(k,t,i,L,wide):
    shape={'RampLR':t,'RampRL':-t,'V':2*abs(t)-1,'A':1-2*abs(t),
           'Zipper':1 if i%2 else -1,'Sunburst':2*abs(t)-1,'Chevron':t}[k]
    dy=98+(L-111)*.56+shape*(32 if wide else 18)
    dx=t*(57 if wide else 32)*dy/153 if k in ('Sunburst','Chevron') else 0
    return dx,dy
groups=[('Calibration',names[:10],5),('Directions',names[10:31],6),('Fans',names[31:64],6),('Tilt',names[64:],6)]
if __name__=='__main__':
    for title,files,cols in groups:
        if len(sys.argv)>1 and title not in sys.argv[1:]:continue
        for f in files:render(f)
        preview(files,title+'.png',cols,112)
    if all((out/f).exists() for f in names):
        assert len(names)==107 and set(names)=={f.name for f in out.glob('*.png')}
        hashes=set()
        for f in names:
            a=Image.open(out/f)
            assert a.size==(256,256) and a.mode=='RGBA' and 'sRGB' in ImageCms.getProfileName(ImageCms.ImageCmsProfile(__import__('io').BytesIO(a.info['icc_profile'])))
            hashes.add(a.tobytes())
            b=a.getchannel('A').point(lambda x:255 if x>12 else 0).getbbox()
            if min(b[:2])<2 or max(b[2:])>254:print(f,b)
        assert len(hashes)==107
        preview(names,'Overview.png',10,112)
        print('107 unique icons verified')


