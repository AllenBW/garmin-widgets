# Night Swim's own: the sea a moment after a drop fell in it, right under the hands' pin; bars of light in steel frames
# that lie on it; and the hands, which are the same bars on thin stems, as pictures the watch turns (parts/Turned.mc).
from eng import *
import eng
JETS=[(0,(3,8,12)),(1,(3,8,12))]
MINT=(222,240,228); BRIGHT=(236,249,240)       # the light in the minutes' marks, and in the hands'. In the bars (lit) it is less, two steps less in
                                               # those between the quarters, and in the screen's own 32 levels, so that it needs no dither (gen_classic.py)
PAINT={'sea':dict(near=(12,106,134),far=(1,16,30),glint=(170,236,244),ring=(5,26,36),ink=(168,204,212),L=MINT,lit=(25,27,26)),
       'black':dict(near=(44,47,51),far=(7,8,9),glint=(176,184,192),ring=(12,13,15),ink=(186,190,186),L=(230,234,218),lit=(26,27,25))}
RO=.420                                        # where the water ends and the minutes' ring begins
rr=R+1e-6
TOW=lambda gx,gy:(gx*Lx+gy*Ly)/math.cos(EL)     # 1: toward the light, -1: away from it
def rings_out(lam0=.125,lam1=.064,amp=.48,inside=.022,reach=.29,phase=.0,peak=.05):
    """the slope and the bend of the water at each distance from the drop: waves long in the middle and shorter further
    out, dying away as they go; their crests a little sharper than their troughs, as water's are"""
    s=np.linspace(0,.75,9000); lam=lam0+(lam1-lam0)*np.clip(s/RO,0,1); ph=np.cumsum(1/lam)*(s[1]-s[0])*2*np.pi+phase
    a=amp*np.exp(-(s/reach)**2.1)*(1-np.exp(-(s/inside)**2)); h=a*lam/(2*np.pi)*(np.cos(ph)+peak*np.cos(2*ph))
    d=np.gradient(h,s); c=np.gradient(d,s); return [np.interp(R,s,v).astype(np.float32) for v in (d,c)]
def water(p,bend=.003,turn=1.45,sky=.62,sun=.30,**k):
    d,c=rings_out(**k); q=1/np.sqrt(1+d*d); nx,ny,nz=-d*X/rr*q,-d*Y/rr*q,q
    t=smooth(.0,.45,R)[...,None]; body=col(p['near'])*(1-t)+col(p['far'])*t
    to=TOW(nx,ny); a=body*np.clip(1+turn*to-bend*c,.10,3)[...,None]           # what is seen into the water, and the light the crests gather
    flat=float(env(0,0,1,3.2,0)); e=np.clip(env(nx,ny,nz,3.2,0)-flat,0,1); a+=(col(p['glint'])-a)*(sky*e)[...,None]          # the sky on it,
    hz=Lz+1; hn=math.sqrt(Lx*Lx+Ly*Ly+hz*hz); b=np.clip((nx*Lx+ny*Ly+nz*hz)/hn,0,1); f0=((hz/hn))**90
    g=np.clip((b**90-f0)/(1-f0),0,1); a+=(1-a)*(sun*g*smooth(.38,.08,R))[...,None]                                             # and a glint of the sun
    return a
def away(ang,r0,r1,off=0.,x=None,y=None):
    """how far each place is from a bar's own line, and which way out is (on the screen)"""
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); u=X*ux+Y*uy; v=-X*uy+Y*ux-off
    du=np.where(u<r0,u-r0,np.where(u>r1,u-r1,0)); d=np.hypot(du,v)+1e-9; return d,(du*ux-v*uy)/d,(du*uy+v*ux)/d,u,v
def cov(d,r): return np.clip((r-d)*N+.5,0,1)
def bar(im,ang,r0,r1,half,frame,L,off=0.,h=.0050):
    w=half+frame; d,gx,gy,u,v=away(ang,r0+w,r1-w,off); full=cov(d,w); eng.PROUD.append(full)
    im.shadow(full,h*COT,h*.45,.55); im.a*=(1-.50*gaussian_filter(full,.0022*N))[...,None]
    t=np.clip((d-half)/frame,0,1); k=np.radians(10+26*smooth(.05,.75,t)); e=env(gx*np.sin(k),gy*np.sin(k),np.cos(k),3.4,.08)
    im.put(full,tone(np.clip(e*1.05*(1-.45*smooth(.80,1.,t)),0,1),STEEL)); im.put(cov(d,half+.0012),col((14,26,32)),.80)
    q=np.clip(d/half,0,1); im.put(cov(d,half),np.clip(np.asarray(L,np.float32)/31*(1-.10*q**3-.24*smooth(.50,1.,q)*np.clip(TOW(gx,gy),0,1)+.07*smooth(.30,.95,q)*np.clip(-TOW(gx,gy),0,1))[...,None],0,1))
MARKS=dict(twin=(.322,.402,.0104,.0050,.0188),one=(.322,.402,.0112,.0052))      # from, to, half the light's width, the frame's; twelve's two, how far to each side
def sea(dial='sea',**k):
    p=PAINT[dial]; im=Img((0,0,0)); eng.PROUD.clear(); im.a=np.clip(water(p,**k),0,1); q=TOW(X/rr,Y/rr)
    im.a*=(1-.55*smooth(RO-.034,RO,R)*np.clip(.50+.65*q,0,1))[...,None]                                                         # the ring stands over the water
    m=smooth(RO-.0006,RO+.0006,R); im.put(m,col(p['ring'])*(1-.62*q)[...,None]*(1+.55*smooth(RO,.4845,R))[...,None])
    im.put(np.clip(ring(im,0,0,RO,.0028),0,1),tone(np.clip(.40-.42*q,.04,1),STEEL),.9)
    a,b,h,f,o=MARKS['twin']; [bar(im,0,a,b,h,f,p['lit'],off=s*o) for s in(-1,1)]
    a,b,h,f=MARKS['one']; [bar(im,i*30,a,b,h,f,[v-2*(i%3>0) for v in p['lit']]) for i in range(1,12)]
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.441,.459,.0036),col(p['ink']),.58); im.put(ticks(im,[i*30 for i in range(12)],.437,.463,.0072),col(p['L']),.86)
    edge(im,JET,op=.45); return im.out()

# ---- what the watch turns: each upright, its pin a whole number of pixels from the foot of the picture and half way
# across (parts/Turned.mc has the same sums), but in the masks. A hand is its shadow, at half the size; its body, with the frame in the steel's middle tone; and
# a white mask of the frame's right side, which the watch lays on in the tone that side has where the hand points, then
# the other way round for the left
HOUR=dict(stem=.0060,r0=.078,r1=.276,half=.0200,frame=.0072); MINUTE=dict(stem=.0060,r0=.078,r1=.403,half=.0142,frame=.0064)
SECOND=dict(tail=.098,tip=.452,half=.0032,r0=.250,r1=.308,bar=.0072,frame=.0042)
FOOT,TAIL=.026,.115
class Up:
    """a picture of its own, `wide` to each side of the pin and `high` over it, in fractions of the dial's width"""
    def __init__(s,wide,high,foot,half=False,right=False):
        w=W/2 if half else W; s.w,s.k=w,8; k=s.k; px=1 if right else math.ceil(wide*w); s.pw,s.pt,s.pf=px+math.ceil(wide*w),math.ceil(high*w)+2,math.ceil(foot*w)
        y,x=np.mgrid[0:(s.pt+s.pf)*k,0:s.pw*k].astype(np.float32); s.v=((x+.5)/k-px)/w; s.u=(s.pt-(y+.5)/k)/w
        s.c=np.zeros(s.v.shape+(3,),np.float32); s.o=np.zeros(s.v.shape,np.float32)
    def edge(s,d): return np.clip(d*s.w*s.k+.5,0,1)                          # 1 where d, in widths, is inside
    def put(s,m,c,op=1.):
        m=m*op; c=np.asarray(c,np.float32); c=c if c.ndim==3 else c.reshape(1,1,3); o=m+s.o*(1-m)
        s.c=np.where(o[...,None]>0,(c*m[...,None]+s.c*(s.o*(1-m))[...,None])/np.maximum(o,1e-6)[...,None],s.c); s.o=o
    def out(s):
        k=s.k; h,w=s.o.shape; o=s.o.reshape(h//k,k,w//k,k).mean((1,3)); c=(s.c*s.o[...,None]).reshape(h//k,k,w//k,k,3).mean((1,3))/np.maximum(o,1e-6)[...,None]
        c[o<1e-4]=0; return Image.fromarray(np.round(np.dstack([c,o]).clip(0,1)*255).astype(np.uint8),'RGBA')
    def bar(s,r0,r1,w):
        a,b=r0+w,r1-w; du=np.where(s.u<a,s.u-a,np.where(s.u>b,s.u-b,0)); d=np.hypot(du,s.v)+1e-9; return d,s.v/d,du/d
def shape(p,h,grow=0.):
    d,_,_=p.bar(h['r0'],h['r1'],h['half']+h['frame']); return np.maximum(p.edge(h['half']+h['frame']+grow-d),p.edge(h['stem']+grow-np.abs(p.v))*p.edge(p.u)*p.edge(h['r0']+.02-p.u))
def turned(kind,dial='sea'):
    L=PAINT[dial]['L']; bright=BRIGHT if dial=='sea' else (242,246,232); dark=col((4,10,15)); name,part=kind.split('-') if '-' in kind else (kind,'')
    if name=='pin':                                                            # over the pin the drop itself, held in a steel frame as the light is: clear, so what
        w,f=.0262,.0058; r=w-f; p=Up(.044,.044,.044); d=np.hypot(p.u,p.v)+1e-9; q=d/r; gx,gy=p.v/d,-p.u/d; lx,ly=Lx/math.cos(EL),Ly/math.cos(EL)   # falls in at its top gathers at its foot
        sh=np.hypot(p.v+lx*.0085,p.u-ly*.0085); p.put(gaussian_filter(p.edge(w-sh),.0032*p.w*p.k),(0,0,0),.50); p.put(p.edge(w+.0016-d),dark,.92)
        t=np.clip((d-r)/f,0,1); k=np.radians(10+26*smooth(.05,.75,t)); p.put(p.edge(w-d),tone(np.clip(env(gx*np.sin(k),gy*np.sin(k),np.cos(k),3.4,.12)*1.08*(1-.40*smooth(.80,1.,t)),0,1),STEEL)); p.put(p.edge(r+.0012-d),dark,.80)
        lo,hi=(col((7,68,92)),col((196,250,254))) if dial=='sea' else (col((40,43,47)),col((226,230,234))); x,y=p.v/r,-p.u/r; to=x*lx+y*ly
        g=(np.clip(.5-.5*to,0,1)**1.7*(.45+.55*smooth(.25,.90,q)))[...,None]; p.put(p.edge(r-d),(lo*(1-g)+hi*g)*(1-.45*smooth(.80,1.,q)*np.clip(.5+.5*to,0,1))[...,None])
        p.put(p.edge(r-d)*np.clip(1.6*np.exp(-((x-lx*.46)**2+(y-ly*.46)**2)/.050),0,1),(1,1,1)); return p.out()
    if name=='second':
        s=SECOND; p=Up(.020,s['tip'],TAIL); w=s['bar']+s['frame']; c=col((236,246,240) if dial=='sea' else (226,98,44))
        d,_,_=p.bar(s['r0'],s['r1'],w); n=p.edge(s['half']-np.abs(p.v))*p.edge(p.u+s['tail'])*p.edge(s['tip']-p.u); e=p.bar(-s['tail'],s['tip'],s['half'])[0]; n=np.minimum(n,p.edge(s['half']-e))
        g=smooth(-.0032,.0032,p.v)[...,None]; p.put(np.maximum(n,p.edge(w-d)),c*(1-.10*g)); p.put(p.edge(s['bar']+.0010-d),dark,.55); p.put(p.edge(s['bar']-d),col(bright)); return p.out()
    h=dict(hour=HOUR,minute=MINUTE)[name]; w=h['half']+h['frame']
    if part=='shade':
        high=dict(hour=.0125,minute=.0165)[name]; b=high*.46; p=Up(w+3*b,h['r1']+3*b,FOOT,half=True)
        m=gaussian_filter(shape(p,h),b*p.w*p.k); p.put(np.clip(m,0,1),(0,0,0),.52); return p.out()
    p=Up(w+.0050,h['r1']+.0050,FOOT,right=part=='side'); d,gv,gu=p.bar(h['r0'],h['r1'],w); t=np.clip((d-h['half'])/h['frame'],0,1); roll=1-.50*smooth(.62,1.,t)
    if part=='side':
        a=p.edge(w-.0010-d)*(1-p.edge(h['half']+.0013-d))*smooth(.10,.85,gv); st=p.edge(h['stem']-.0008-p.v)*p.edge(p.v)*p.edge(p.u)*p.edge(h['r0']+.02-p.u)*(1-p.edge(w-d)); roll=np.where(p.u<h['r0'],1.,roll)
        p.put(np.maximum(a,st),np.repeat((roll*(1-.10*np.abs(p.u/h['r1']-.55)))[...,None],3,-1)); return p.out()
    p.put(shape(p,h,.0018),dark,.92); p.put(shape(p,h),tone(.46*np.where(p.edge(w-d)>0,roll,1.).astype(np.float32),STEEL)); p.put(p.edge(h['half']+.0013-d),dark,.80)
    q=np.clip(d/h['half'],0,1); p.put(p.edge(h['half']-d),np.clip(col(bright)*(1-.13*q**3)[...,None],0,1)); return p.out()
