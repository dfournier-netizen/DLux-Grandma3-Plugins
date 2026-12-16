from PIL import Image,ImageDraw,ImageCms,ImageFont,ImageChops
from zipfile import ZipFile, ZIP_DEFLATED
from pathlib import Path
from math import sin,cos,radians
import re,sys
root=Path(__file__).resolve().parent
brief=root/'DLuxPositions_IconBrief_20261214_102319.md'
names=re.findall(r'`(DP_\w+\.png)`',brief.read_text(encoding='utf-8'))
states=root/'PNG_States'
out=root/'PNG'
out.mkdir(exist_ok=True)
profile=ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()
S=4
white='#fff5dc'
amber='#ffb438'
grey='#929da7'
dim='#55606b'
offset=(0,0)
def pts(p):return [(round(x*S+offset[0]),round(y*S+offset[1])) for x,y in p]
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
def artwork(name,state=None):
    global im,d,layer,layerdraw,white,amber,grey,dim,S,offset
    S,offset=(3,(128,201)) if state else (4,(0,0))
    white,amber,grey,dim=(
        ('#1a1d21','#c8780a','#55606b','#c5cbd1') if state=='On' else
        ('#fff5dc','#ffb438','#929da7','#55606b'))
    im=Image.new('RGBA',(1024,1024))
    layer=im.copy()
    d=ImageDraw.Draw(im)
    layerdraw=ImageDraw.Draw(layer)
    args=name[3:-4].split('_')
    if args[0]=='Cal':cal(args[1])
    else:look(*args,compact=bool(state))
    return im

def render(name):
    artwork(name).resize((256,256),Image.Resampling.LANCZOS).save(out/name,icc_profile=profile)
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

def look(key,level=None,width=None,*,compact=False):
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
    # Keep the badges on fixed anchors below the longest look.
    bx,by,wx=(178,195,65) if compact else (218,198,40)
    if level:
        for j,k in enumerate(['High','Mid','Low']):box(bx,by+j*16,26,11,white if k==level else dim)
    if width:
        for s in (-1,1):line([(wx+s*5,by+42),(wx+s*(26 if wide else 11),by+7)],white,7)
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
def circle(radius):
    mask=Image.new('L',(1024,1024))
    edge=512-radius*4
    ImageDraw.Draw(mask).ellipse((edge,edge,1023-edge,1023-edge),fill=255)
    return mask

def state_name(f,state):
    return f[:-4]+'_'+state+'.png'

def build_states(selected):
    assert len(set(names))==len(names)==107
    states.mkdir(exist_ok=True)
    alpha=circle(124).resize((256,256),Image.Resampling.BOX)
    inner=circle(121)
    backgrounds={'On':Image.new('RGBA',inner.size,'white'),
                 'Off':Image.new('RGBA',inner.size,'#55606b')}
    backgrounds['Off'].paste('black',(0,0,1024,1024),inner)
    for title,files,_ in groups:
        if selected and title not in selected:continue
        for f in files:
            with Image.open(out/f) as original:
                assert artwork(f).resize((256,256),Image.Resampling.LANCZOS).tobytes()==original.tobytes(),f
            for state in ('Off','On'):
                art=artwork(f,state)
                shape=art.getchannel('A')
                if state=='Off':
                    assert not ImageChops.subtract(shape,inner).getbbox(),f
                    off_shape=shape
                else:
                    assert not ImageChops.difference(off_shape,shape).getbbox(),f
                button=Image.alpha_composite(backgrounds[state],art)
                button=button.resize((256,256),Image.Resampling.LANCZOS)
                button.putalpha(alpha)
                button.save(states/state_name(f,state),icc_profile=profile)
        print(title,len(files),'pairs verified',flush=True)
    expected=[state_name(f,s) for f in names for s in ('Off','On')]
    if selected and not all((states/f).exists() for f in expected):return
    assert {p.name for p in states.glob('*.png')}==set(expected)
    unique=set()
    for f in expected:
        with Image.open(states/f) as icon:
            assert icon.mode=='RGBA' and icon.size==(256,256)
            assert icon.getchannel('A').tobytes()==alpha.tobytes()
            unique.add(icon.tobytes())
    assert len(unique)==214
    state_preview()
    archive=root/'DLuxPositions_States.zip'
    with ZipFile(archive,'w',ZIP_DEFLATED) as z:
        for f in expected:z.write(states/f,'PNG_States/'+f)
        z.write(root/'_preview_states.png','_preview_states.png')
    with ZipFile(archive) as z:
        assert z.testzip() is None and len(z.namelist())==215

def state_preview():
    bg='#1e1e1e'
    cols,step,row=6,246,140
    margin=32
    w=2*margin+cols*step
    h=232+sum(52+row*((len(files)+cols-1)//cols) for _,files,_ in groups)
    sheet=Image.new('RGB',(w,h),bg)
    pen=ImageDraw.Draw(sheet)
    def label(x,y,value,size,color='#eeeeee',bold=False,anchor='lm'):
        font=ImageFont.truetype('segoeuib.ttf' if bold else 'segoeui.ttf',size)
        pen.text((x,y),value,font=font,fill=color,anchor=anchor)
    def pair(f,x,y,size):
        for s,dx in [('Off',-size-4),('On',4)]:
            with Image.open(states/state_name(f,s)) as src:
                tile=src.resize((size,size),Image.Resampling.LANCZOS)
                sheet.paste(tile,(x+dx,y),tile)
        title=f[3:-4].replace('Cal_','').replace('_','  ')
        label(x,y+size+13,title,14,'#dadde1',anchor='mm')
    label(margin,38,'DLux Positions',33,bold=True)
    label(w-margin,40,'107 pairs     /     Off on the left     •     On on the right',18,'#c6cbd1',anchor='rm')
    label(margin,91,'64 px',18,'#ffb438',True)
    samples=[names[i] for i in (0,9,10,28,32,37,52,65,100)]
    for j,f in enumerate(samples):
        pair(f,margin+82+164*j,116,64)
    y=214
    for title,files,_ in groups:
        pen.line((margin,y,w-margin,y),fill='#45494e',width=1)
        heading={'Directions':'Directions and splits','Fans':'Fans and crosses','Tilt':'Tilt patterns and Home'}.get(title,title)
        label(margin,y+23,heading,20,'#ffb438',True)
        label(w-margin,y+23,str(len(files))+' pairs',16,'#bcc3ca',anchor='rm')
        y+=52
        for j,f in enumerate(files):
            pair(f,margin+step//2+(j%cols)*step,y+(j//cols)*row,104)
        y+=row*((len(files)+cols-1)//cols)
    sheet.save(root/'_preview_states.png',icc_profile=profile)

if __name__=='__main__' and '--states' in sys.argv:
    build_states([arg for arg in sys.argv[1:] if arg!='--states'])
elif __name__=='__main__':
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


