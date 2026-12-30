# The classical faces' bench: dials, bevelled markers and faceted hands lit from one place, the light that
# designs/classic/mc/Light.mc puts on the watch's own hands. Every length is a fraction of the dial's width.
import numpy as np, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy.ndimage import gaussian_filter, gaussian_filter1d
import os
W=int(os.environ.get('DW',454)); SS=int(os.environ.get('DSS',4)); N=W*SS; C=N/2
import pathlib
HERE=pathlib.Path(__file__).resolve().parent; DESIGNS=HERE.parent.parent
F=str(HERE.parent/'fonts')+'/'
yy,xx=np.mgrid[0:N,0:N].astype(np.float32)
X=(xx+.5-C)/N; Y=(yy+.5-C)/N          # fractions of the width, y down
R=np.hypot(X,Y); TH=np.arctan2(X,-Y)     # clockwise from twelve
AZ=math.radians(-42); EL=math.radians(38)
Lx,Ly,Lz=math.sin(AZ)*math.cos(EL),-math.cos(AZ)*math.cos(EL),math.sin(EL)
COT=1/math.tan(EL)
def smooth(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def pol(ang,r): a=math.radians(ang); return (C+N*r*math.sin(a), C-N*r*math.cos(a))
def col(c): return np.array(c,np.float32)/255
class Img:
    def __init__(s,base): s.a=np.zeros((N,N,3),np.float32)+col(base)
    def mask(s,draw):
        m=Image.new('L',(N,N),0); draw(ImageDraw.Draw(m)); return np.asarray(m,np.float32)/255
    def put(s,m,c,op=1.):
        c=np.asarray(c,np.float32); c=c if c.ndim==3 else c.reshape(1,1,3); s.a+= (c-s.a)*(m*op)[...,None]
    def shadow(s,m,h,blur,op):
        dx,dy=-Lx*h*N,-Ly*h*N
        sh=np.roll(np.roll(m,int(round(dx)),1),int(round(dy)),0); sh=gaussian_filter(sh,blur*N)
        s.a*=(1-op*np.clip(sh,0,1))[...,None]
    def out(s):
        im=Image.fromarray((np.clip(s.a,0,1)*255).astype(np.uint8)); im=im.resize((W,W),Image.LANCZOS)
        e=Image.new('L',(N,N),0); ImageDraw.Draw(e).ellipse((3,3,N-4,N-4),fill=255); e=e.resize((W,W),Image.LANCZOS)
        return Image.composite(im,Image.new('RGB',(W,W)),e)
F2=(math.sin(math.radians(66))*math.cos(math.radians(32)),-math.cos(math.radians(66))*math.cos(math.radians(32)),math.sin(math.radians(32)))
def env(nx,ny,nz,k=3.2,amb=.10):
    # what a polished facet mirrors: one soft window, dark elsewhere
    rx,ry,rz=2*nz*nx,2*nz*ny,2*nz*nz-1
    d=rx*Lx+ry*Ly+rz*Lz
    d2=rx*F2[0]+ry*F2[1]+rz*F2[2]   # a second, paler window to the right: no hand is ever flat
    return np.clip(amb+(1-amb)*np.exp(k*(d-1))+.27*np.exp(4.2*(d2-1)),0,1)
def facet(ang,tilt,side,k=3.2,amb=.10):
    # side -1/+1: the face to the left/right of a hand pointing at ang
    a=math.radians(ang); px,py=math.cos(a)*side,math.sin(a)*side; t=math.radians(tilt)
    return float(env(px*math.sin(t),py*math.sin(t),math.cos(t),k,amb))
def aniso(T,power=26,lo=.0):
    # brushed metal: bright where the groove lies across the light
    hx,hy=Lx,Ly; hz=Lz+1; n=math.sqrt(hx*hx+hy*hy+hz*hz); d=(T[0]*hx+T[1]*hy)/n
    return (1-d*d)**power
def noise1(n,seed,sig=(0.6,2.5,9)):
    r=np.random.default_rng(seed); o=0
    for s in sig:
        q=gaussian_filter1d(r.standard_normal(n),s,mode='wrap'); o=o+q/q.std()
    return (o/len(sig)).astype(np.float32)
def sunray(seed=1,power=9,grain=.05):
    T=(np.sin(TH),-np.cos(TH)); b=aniso(T,power)
    n=noise1(7200,seed); i=((TH/(2*np.pi)%1)*7200).astype(int)%7200
    return b*(1+0)+grain*n[i]*(.35+b)
def rings(seed=2,power=9,grain=.05,cx=0,cy=0,step=2600):
    x,y=X-cx,Y-cy; r=np.hypot(x,y)+1e-6; b=aniso((-y/r,x/r),power)
    n=noise1(4096,seed); return b+grain*n[(r*step*2).astype(int)%4096]*(.35+b)
def brushed(seed=3,grain=.05,ang=0,aspect=60):
    r=np.random.default_rng(seed); q=gaussian_filter1d(gaussian_filter1d(r.standard_normal((N,N)).astype(np.float32),aspect*SS/4,axis=0,mode='wrap'),.45*SS/2,axis=1,mode='wrap'); return grain*q/q.std()
def tone(b,stops):
    # brightness 0..1 to a metal's colour
    s=np.array([x[0] for x in stops],np.float32); c=np.array([x[1] for x in stops],np.float32)/255
    b=np.clip(b,0,1); return np.stack([np.interp(b,s,c[:,i]) for i in range(3)],-1).astype(np.float32)
def shade(v,stops): 
    s=[x[0] for x in stops]; return np.array([np.interp(v,s,[x[1][i]/255 for x in stops]) for i in range(3)],np.float32)
STEEL=[(0,(26,28,32)),(.25,(84,88,94)),(.55,(168,172,178)),(.8,(232,234,238)),(1,(255,255,255))]
STEELD=[(0,(18,20,24)),(.25,(58,62,70)),(.55,(118,124,134)),(.8,(206,210,216)),(1,(255,255,255))]
GOLDD=[(0,(48,28,10)),(.25,(104,68,26)),(.55,(164,118,56)),(.8,(236,204,140)),(1,(255,246,220))]
GOLD=[(0,(58,36,14)),(.25,(132,92,42)),(.55,(206,164,96)),(.8,(246,220,164)),(1,(255,246,220))]
BLUED=[(0,(8,12,34)),(.25,(16,30,92)),(.55,(34,70,176)),(.8,(84,140,240)),(1,(190,216,255))]
BLUEDD=[(0,(6,9,26)),(.25,(11,20,64)),(.55,(24,48,128)),(.8,(64,112,210)),(1,(176,204,255))]
JET=[(0,(6,6,8)),(.25,(20,20,24)),(.55,(52,54,60)),(.8,(120,124,132)),(1,(200,204,212))]
PROUD=[]
def poly(im,pts): return im.mask(lambda d:d.polygon(pts,fill=255))
def hand(im,ang,outline,stops,tilt=24,h=.006,op=.55,k=3.2,amb=.10,line=None,shadow=True):
    """outline: [(r, halfwidth)] from tail to tip; two faces either side of the ridge"""
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); px,py=math.cos(a),math.sin(a)
    P=lambda r,w:(C+N*(r*ux+w*px),C+N*(r*uy+w*py))
    L=[P(r,-w) for r,w in outline]; Rr=[P(r,w) for r,w in outline]; mid=[P(r,0) for r,w in outline]
    full=poly(im,L+Rr[::-1])
    if shadow: im.shadow(full,h,h*.45,op)
    if line is not None: im.put(gaussian_filter(im.mask(lambda d:d.line(L+Rr[::-1]+[L[0]],fill=255,width=int(SS*1.6),joint='curve')),1),line,.9)
    im.put(poly(im,L+mid[::-1]),shade(facet(ang,tilt,-1,k,amb),stops)); im.put(poly(im,Rr+mid[::-1]),shade(facet(ang,tilt,1,k,amb),stops))
    return full
def baton(im,ang,r0,r1,w,stops,tilt=33,h=.0050,off=0,bev=None,inlay=None):
    """an applied marker standing h off the dial: a roof along it, a bevel at each end, its own shadow"""
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); px,py=math.cos(a),math.sin(a); b=w*.5 if bev is None else bev; w2=w/2
    P=lambda r,s:(C+N*(r*ux+(s+off)*px),C+N*(r*uy+(s+off)*py))
    full=poly(im,[P(r0,-w2),P(r1,-w2),P(r1,w2),P(r0,w2)]); PROUD.append(full)
    im.shadow(full,h*COT,h*.42,.46); im.a*=(1-.38*gaussian_filter(full,.0016*N))[...,None]   # cast, and contact
    g=np.clip(((X*ux+Y*uy)-r0)/(r1-r0),0,1)
    def face(pts,v,k=.10): m=poly(im,pts); im.put(m,tone(np.clip(v+k*(g-.5),0,1),stops))
    face([P(r0,-w2),P(r1,-w2),P(r1-b,0),P(r0+b,0)],facet(ang,tilt,-1)); face([P(r0,w2),P(r1,w2),P(r1-b,0),P(r0+b,0)],facet(ang,tilt,1))
    face([P(r1,-w2),P(r1,w2),P(r1-b,0)],facet(ang-90,tilt,1)); face([P(r0,-w2),P(r0,w2),P(r0+b,0)],facet(ang+90,tilt,1))
    ln=im.mask(lambda d:d.line([P(r0+b,0),P(r1-b,0)],fill=255,width=max(1,int(SS*.7)))); im.put(ln,tone(np.full((N,N),.97,np.float32),stops),.55)
def disc(im,x,y,r): return im.mask(lambda d:d.ellipse((C+N*(x-r),C+N*(y-r),C+N*(x+r),C+N*(y+r)),fill=255))
def ring(im,x,y,r,w): return disc(im,x,y,r+w/2)-disc(im,x,y,r-w/2)
def hub(im,r,stops,h=.004,x=0,y=0):
    m=disc(im,x,y,r); im.shadow(m,h,h*.5,.5); q=np.clip(1-((X-x)**2+(Y-y)**2)/r**2,0,1); nz=np.sqrt(.75+.25*q)
    s=np.sqrt(np.clip(1-nz**2,0,1)); rr=np.hypot(X-x,Y-y)+1e-6; b=env((X-x)/rr*s,(Y-y)/rr*s,nz); im.put(m,tone(b,stops))
def tick(im,ang,r0,r1,w,x=0,y=0):
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); px,py=math.cos(a),math.sin(a); w2=w/2
    P=lambda r,s:(C+N*(x+r*ux+s*px),C+N*(y+r*uy+s*py)); return [P(r0,-w2),P(r1,-w2),P(r1,w2),P(r0,w2)]
def ticks(im,angs,r0,r1,w,x=0,y=0):
    def d(D):
        for a in angs: D.polygon(tick(im,a,r0,r1,w,x,y),fill=255)
    return im.mask(d)
def text(im,s,font,size,x,y,track=0,rot=0):
    f=ImageFont.truetype(F+font+'-normal.ttf',int(size*N)); 
    w=[f.getlength(c) for c in s]; tot=sum(w)+track*N*(len(s)-1); asc=f.getbbox('0' if s[0].isdigit() else 'H'); 
    m=Image.new('L',(int(tot+N*.05),int(size*N*2)),0); d=ImageDraw.Draw(m); px=N*.025
    for c,wi in zip(s,w): d.text((px,size*N*.5),c,font=f,fill=255); px+=wi+track*N
    b=m.getbbox(); m=m.crop(b)
    if rot: m=m.rotate(-rot,expand=True,resample=Image.BICUBIC)
    o=Image.new('L',(N,N),0); o.paste(m,(int(C+N*x-m.width/2),int(C+N*y-m.height/2))); return np.asarray(o,np.float32)/255
def hm(h,m,s=0): return ((h%12)+m/60)*30,(m+s/60)*6,s*6
def edge(im,stops=None,r=.4845,h=.013,op=.50):
    """the inner ring that slopes down to the dial, and the shade it throws on the side the light comes from"""
    stops=stops or STEEL; k=h*COT; sx,sy=X+Lx/math.cos(EL)*k,Y+Ly/math.cos(EL)*k
    im.a*=(1-op*smooth(r-.010,r+.004,np.hypot(sx,sy)))[...,None]; im.a*=(1-.16*smooth(r-.05,r,R))[...,None]
    t=math.radians(52); b=env(-X/(R+1e-6)*math.sin(t),-Y/(R+1e-6)*math.sin(t),math.cos(t),2.4,.08)
    m=smooth(r-.0008,r+.0008,R); im.put(m,tone(b*.92*(1-.35*smooth(r+.006,.5,R)),stops)); im.put(np.clip(ring(im,0,0,r,.0016),0,1),col((255,255,255)),.18)
def recess(im,m,depth,op=.55):
    """a floor below the dial: the wall on the light's side shades it"""
    k=depth*COT*N; dx,dy=-Lx/math.cos(EL)*k,-Ly/math.cos(EL)*k
    sh=np.roll(np.roll(1-m,int(round(dx)),1),int(round(dy)),0); im.a*=(1-op*gaussian_filter(sh,depth*N*.35)*m)[...,None]
def lit(img): 
    a=np.asarray(img.convert('RGB')).max(-1); m=np.hypot(*np.mgrid[-W//2:W//2,-W//2:W//2])<W//2; return (a[m]>24).mean()*100
