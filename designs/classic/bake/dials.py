from eng import *
import eng
import sys,os
SILVER=[(0,(120,122,124)),(.25,(168,170,171)),(.5,(204,205,204)),(.75,(232,232,229)),(1,(252,252,250))]
NIGHT=[(0,(4,8,22)),(.25,(10,22,54)),(.5,(20,44,98)),(.75,(44,84,158)),(1,(110,150,214))]
CHAMP=[(0,(126,100,64)),(.25,(172,144,100)),(.5,(210,184,140)),(.75,(236,216,176)),(1,(255,246,222))]
ICE=[(0,(100,106,116)),(.25,(152,159,169)),(.5,(194,200,207)),(.75,(227,231,235)),(1,(252,253,255))]     # Sunday Best's silver: cool, as its blue hand is
SALMON=[(0,(130,88,70)),(.25,(178,130,108)),(.5,(213,165,142)),(.75,(236,196,175)),(1,(253,228,214))]
INK=col((22,22,26))
DAUPH=lambda L,w:[(-.052,w*.30),(0,w*.5),(L,0.0008)]
def dauph(L,w): return [(-.05,.004),(.055,w/2),(L,.0011)]
def leaf(L,w,tail=.045):
    p=[(-tail,.0045),(0,.0045)]
    for i in range(0,25):
        t=i/24; p.append((.02+(L-.02)*t, max(.0012,w/2*math.sin(math.pi*t**.80)+.0035*(1-t))))
    return p
def lance(L,w,tail=.06): return [(-tail,w*.36),(L*.80,w*.5),(L,.0011)]
def sword(L,w,tail=.05): return [(-tail,w*.22),(0,w*.22),(.05,w*.26),(L*.80,w*.5),(L,.0015)]
def seconds(im,s,c,L=.43,tail=.10,w=.0052):
    m=poly(im,tick(im,s,-tail,L,w)); m=np.maximum(m,ticks(im,[s],-tail,-tail+.045,w*2.2)); im.shadow(m,.007,.003,.4); im.put(m,c); return m

BARE=True
GOLDM=[(0,(70,46,18)),(.25,(120,82,34)),(.55,(178,132,66)),(.8,(232,194,126)),(1,(255,240,206))]
RIMS={'silver':STEEL,'champagne':STEEL,'midnight':STEEL}
def heirloom(dial='silver'):
    D={'silver':ICE,'midnight':NIGHT,'champagne':CHAMP}[dial]; im=Img((0,0,0)); eng.PROUD.clear()
    k=.0 if dial!='midnight' else -.10
    im.a=tone(.43+k+.50*sunray(1,8,.020)-.09*(R*2)**2,D)
    pr=col((28,47,124)) if dial!='midnight' else col((226,230,236))
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.452,.471,.0030),pr,.9); im.put(ticks(im,[i*30 for i in range(12)],.448,.471,.0060),pr,.95)
    mk={'silver':STEELD,'champagne':STEELD,'midnight':STEEL}[dial]
    for i in range(12):
        if i==0: [baton(im,0,.345,.437,.0128,mk,off=o) for o in (-.0096,.0096)]
        else: baton(im,i*30,.345,.437,.0132,mk)
    edge(im,RIMS[dial]); return im.out()

from roman import ROM, outlines
def roman(im,k,ang,r0,r1,wt=.0118,th=.0036,join=True):
    return im.mask(lambda d:[d.polygon([(C+N*x,C+N*y) for x,y in t],fill=255) for t in outlines(k,ang,r0,r1,wt,th,join)])
ENRIM=[(0,(92,92,96)),(.25,(150,150,154)),(.55,(202,202,204)),(.8,(238,238,238)),(1,(255,255,255))]
def enamel(dial='white'):
    dark=dial=='black'; im=Img((14,14,16) if dark else (246,244,238)); eng.PROUD.clear(); im.a*=(1-.06*smooth(.16,.50,R))[...,None]
    bk=col((238,234,222) if dark else (23,21,26)); nz=gaussian_filter(np.random.default_rng(5).standard_normal((N,N)).astype(np.float32),SS*5); im.a*=(1+.0012*nz/nz.std())[...,None]   # fired, never dead flat
    P_=np.zeros((N,N),np.float32)
    for m in [ring(im,0,0,.473,.0023),ring(im,0,0,.453,.0023),ticks(im,[i*6 for i in range(60)],.453,.473,.0030),ticks(im,[i*30 for i in range(12)],.453,.473,.0098)]+[roman(im,ROM[i],i*30,.332,.431) for i in range(12) if i!=6]: P_=np.maximum(P_,m)
    im.a*=(1-.05*np.roll(gaussian_filter(P_,SS*1.2),SS,0))[...,None]; im.put(P_,bk)   # paint lies on the glass, so it has the least of an edge
    y=.262; r=.106; m=disc(im,0,y,r); im.put(m,col((20,20,23) if dark else (243,241,234))); recess(im,m,.0062,.42)
    q=(X*Lx+(Y-y)*Ly)/r/math.cos(EL); im.put(np.clip(ring(im,0,y,r+.0012,.0052),0,1),np.stack([.78-.20*q]*3,-1)*(col((255,253,248)) if not dark else col((74,74,80))))
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.086,.095,.0024,0,y),bk,.78); im.put(ticks(im,[i*30 for i in range(12)],.079,.095,.0046,0,y),bk)
    gl=np.exp(-(((X+.20)*.8+(Y+.24)*.6)/.085)**2)*np.exp(-(((X+.20)*-.6+(Y+.24)*.8)/.20)**2); im.a+=(1-im.a)*(.10*gl)[...,None]   # one soft window in the glaze
    edge(im,STEEL if dark else ENRIM,op=.30); return im.out()

COPPER=[(0,(74,42,30)),(.25,(136,84,62)),(.55,(204,146,118)),(.8,(246,204,180)),(1,(255,238,226))]
def sector(dial='salmon'):
    D=SALMON if dial=='salmon' else SILVER; im=Img((0,0,0)); eng.PROUD.clear(); bk=col((34,22,20)) if dial=='salmon' else INK
    a=tone(.36+.54*rings(5,7,.030),D); b=tone(.47-.16*(X*Lx+Y*Ly)/math.cos(EL)*2+brushed(7,.020),D); c=tone(.38+.50*rings(9,7,.034),D)
    im.a=a; m1=disc(im,0,0,.394); m2=disc(im,0,0,.234); im.put(m1,b); im.put(m2,c)
    if dial=='salmon': im.a*=1-col((74,104,120))*(1.05*smooth(.16,.50,R))[...,None]     # the copper deepens outward
    hi=col((255,236,224)) if dial=='salmon' else col((255,255,255))
    for r_,w in ((.394,.0030),(.234,.0028)): im.put(ring(im,0,0,r_+.0030,.0020),hi,.55); im.put(ring(im,0,0,r_,w),bk,.92)
    im.put(ring(im,0,0,.470,.0022),bk,.92); im.put(ring(im,0,0,.449,.0022),bk,.92); im.put(ticks(im,[i*6 for i in range(60)],.449,.470,.0028),bk,.92); im.put(ticks(im,[i*30 for i in range(12)],.440,.475,.0084),bk)
    for i,t in ((0,'12'),(3,'3'),(9,'9')):
        x,y=.314*math.sin(i*math.pi/6),-.314*math.cos(i*math.pi/6); im.put(text(im,t,'josefin-sans-latin-500',.114,x,y,-.002),bk)
    im.put(ticks(im,[i*30 for i in range(12) if i%3],.246,.394,.0044),bk)
    y=.268; r=.102; d=disc(im,0,y,r); im.put(d,tone(.36+.50*rings(11,7,.034,0,y,3000),D)); recess(im,d,.0050,.45)
    q=(X*Lx+(Y-y)*Ly)/r/math.cos(EL); im.put(np.clip(ring(im,0,y,r+.0016,.0056),0,1),tone(.60-.30*q,COPPER if dial=='salmon' else STEEL))
    im.put(ring(im,0,y,.091,.0020),bk,.85); im.put(ticks(im,[i*30 for i in range(12)],.076,.091,.0044,0,y),bk); im.put(ticks(im,[i*6 for i in range(60) if i%5],.083,.091,.0022,0,y),bk,.75)
    edge(im,STEEL); return im.out()

LUM=col((236,219,176)); GLOW=col((126,236,190))
def lumebits(im,f='jost-latin-600',tw=.0125):
    B=[]
    for i in range(1,12):
        a=i*math.pi/6; B.append(text(im,str(i),f,.128,.352*math.sin(a),-.352*math.cos(a),-.002))
    B.append(im.mask(lambda d:d.polygon([(C+N*x,C+N*y) for x,y in ((0,-.318),(-.036,-.400),(.036,-.400))],fill=255)))
    return np.clip(sum(B),0,1), ticks(im,[i*30 for i in range(12)],.440,.472,tw)
def lume(dial='cream'):
    LUM={'cream':col((236,219,176)),'ice':col((222,232,236))}[dial]
    im=Img((40,41,44)); eng.PROUD.clear(); g=np.random.default_rng(4).standard_normal((N,N)).astype(np.float32); g=gaussian_filter(g,SS*.55); im.a+=(g/g.std()*.0110)[...,None]
    im.a*=((1-.80*smooth(.08,.47,R))*(1-.75*(X*Lx+Y*Ly)/math.cos(EL)*-1))[...,None]
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.449,.470,.0040),col((214,211,202)),.88)
    n,p=lumebits(im); m=np.maximum(n,p); eng.PROUD.append(m)
    im.shadow(m,.0022*COT,.0011,.75)          # a coat of paint with a rounded shoulder
    hgt=np.sqrt(np.clip(gaussian_filter(m,SS*1.5)*2-1,0,1)); gy,gx=np.gradient(gaussian_filter(hgt,SS*.7)); lt=np.clip(-(gx*Lx+gy*Ly)*SS*1.1,-.13,.07)
    gr=gaussian_filter(np.random.default_rng(6).standard_normal((N,N)).astype(np.float32),SS*.8); im.put(m,np.clip(LUM*(1+.016*(gr/gr.std())[...,None])+lt[...,None],0,1))
    edge(im,JET,op=.6); return im.out()

def moonphase(y,mo,d,hh=12):
    import datetime as dt
    t=(dt.datetime(y,mo,d,hh)-dt.datetime(2000,1,1,12)).total_seconds()/86400; r=math.radians
    Ls=280.46646+.98564736*t; g=r(357.52911+.98560028*t); ls=Ls+1.914602*math.sin(g)+.02*math.sin(2*g)
    L=218.3164477+13.17639648*t; D_=r(297.8501921+12.19074912*t); M=r(134.9633964+13.06499295*t); Fm=r(93.272095+13.22935024*t)
    lm=L+6.288774*math.sin(M)+1.274027*math.sin(2*D_-M)+.658314*math.sin(2*D_)+.213618*math.sin(2*M)-.185116*math.sin(g)-.114332*math.sin(2*Fm)
    e=(lm-ls)%360; return e,(1-math.cos(r(e)))/2
def moonimg(im,x,y,r,elong,south=False):
    A=Image.open(eng.HERE/'albedo.png'); al=np.asarray(A,np.float32)/255
    u=(X-x)/r; v=(Y-y)/r; rr=np.hypot(u,v); ins=np.clip((1-rr)*r*N+.5,0,1)
    if south: u,v=-u,-v
    ix=np.clip(((u+1)/2*399),0,399).astype(int); iy=np.clip(((v+1)/2*399),0,399).astype(int); z=np.sqrt(np.clip(1-rr*rr,0,1))
    a=math.radians(elong); lit_=np.clip((u*math.sin(a)-z*math.cos(a))*3.2+.05,0,1)**.7
    b=gaussian_filter(al,1.2)[iy,ix]; b=np.clip((b-b[ins>.5].min())/(np.percentile(b[ins>.5],99)-b[ins>.5].min()),0,1)
    c=(.42+.58*b)[...,None]*col((255,244,220)); dark=col((30,40,66))*(.35+.35*b)[...,None]
    im.put(ins,dark*(1-lit_[...,None])+c*lit_[...,None])
GILT=col((214,208,190))
def moonface(dial='blue',south=None):
    """the windows are empty and the Moon is full: the watch writes the day and paints the Moon's dark part (faces/gibbous/Phase.mc)"""
    blue=dial=='blue'; im=Img((0,0,0)); eng.PROUD.clear(); mk=STEEL if blue else STEELD; wt=col((232,235,240)) if blue else INK
    im.a=tone(.10+.44*sunray(13,8,.018)-.03*(R*2)**2,NIGHT) if blue else tone(.43+.50*sunray(13,8,.020)-.09*(R*2)**2,SILVER)
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.452,.471,.0030),wt,.9); im.put(ticks(im,[i*30 for i in range(12)],.448,.471,.0060),wt)
    for i in range(12):
        if i==0: [baton(im,0,.345,.437,.0128,mk,off=o) for o in(-.0096,.0096)]
        else: baton(im,i*30,.345,.437,.0132,mk)
    yb=-.196
    for x,hw in ((-.0735,.1050),(.1120,.0610)):
        hh=.0440
        def box(D,g): D.rounded_rectangle((C+N*(x-hw-g),C+N*(yb-hh-g),C+N*(x+hw+g),C+N*(yb+hh+g)),radius=N*(.006+g*.5),fill=255)
        fr=im.mask(lambda d:box(d,.0024 if blue else .0056)); im.shadow(fr,.0012*COT,.0010,.4); bx=im.mask(lambda d:box(d,0)); dx=np.abs(X-x)-hw; dy=np.abs(Y-yb)-hh
        top=(dy>dx); nx=np.where(top,0,np.sign(X-x)); ny=np.where(top,np.sign(Y-yb),0); t_=math.radians(38); im.put(fr,tone(env(-nx*math.sin(t_),-ny*math.sin(t_),np.full_like(nx,math.cos(t_),dtype=np.float32)),STEEL))
        im.put(bx,col((8,13,34) if blue else (250,250,246))); recess(im,bx,.0050,.55 if blue else .38)
    y=.216; r=.100; dc=disc(im,0,y,r); rr=np.hypot(X,Y-y)+1e-6; t_=math.radians(38)
    im.put(disc(im,0,y,r+.0068),tone(env(-X/rr*math.sin(t_),-(Y-y)/rr*math.sin(t_),np.full((N,N),math.cos(t_),np.float32)),STEEL)); im.put(dc,tone(.06+.10*rings(21,7,.02,0,y,3000),NIGHT))
    def star(D,cx,cy,q): D.polygon([(C+N*(cx+(q if j%2==0 else q*.38)*math.sin(j*math.pi/5)),C+N*(cy-(q if j%2==0 else q*.38)*math.cos(j*math.pi/5))) for j in range(10)],fill=255)
    for j in range(12):
        a=math.radians(15+30*j); rad_=.0855; im.put(im.mask(lambda D:star(D,rad_*math.sin(a),y-rad_*math.cos(a),.0052 if j%2 else .0036)),GILT,.95)
    engraved(im,0,y,.070,180,south=='south'); recess(im,dc,.0055,.50); edge(im,STEEL); return im.out()
def engraved(im,x,y,r,elong,south=False):
    """the real map of the Moon cut into a gilt disc, its edge the night's own terminator"""
    al=np.asarray(Image.open(eng.HERE/'albedo.png'),np.float32)/255; u=(X-x)/r; v=(Y-y)/r; rr=np.hypot(u,v); ins=np.clip((1-rr)*r*N+.5,0,1)
    if south: u,v=-u,-v
    ix=np.clip((u+1)/2*399,0,399).astype(int); iy=np.clip((v+1)/2*399,0,399).astype(int); z=np.sqrt(np.clip(1-rr*rr,0,1)); a=math.radians(elong)
    lit_=np.clip((u*math.sin(a)-z*math.cos(a))*r*N/1.6+.5,0,1); s=gaussian_filter(al,5.0); s=(s-np.percentile(al,55))/.35; b=np.clip(s[iy,ix],-1,1)
    gy,gx=np.gradient(gaussian_filter(al,3.2)); rel=np.clip(-(gx*Lx+gy*Ly)[iy,ix]*2.2,-.03,.03); dome=(-(X-x)*Lx-(Y-y)*Ly)/r*-.10
    c=GILT*(.84+.12*b+rel+dome)[...,None]; dk=col((24,34,66))*(1+.25*b)[...,None]; im.put(ins,dk*(1-lit_[...,None])+c*lit_[...,None])
# ---- always-on: the same watch in a dark room, only edges lit
def aod(kind,h=10,m=9,date=(2026,12,28)):
    im=Img((0,0,0)); ah,am,_=hm(h,m,0)
    def ol(ang,o,c,w=1.6,fill=None):
        if BARE: return
        a=math.radians(ang); P=lambda r,q:(C+N*(r*math.sin(a)+q*math.cos(a)),C+N*(-r*math.cos(a)+q*math.sin(a)))
        L=[P(r,-q) for r,q in o]+[P(r,q) for r,q in o][::-1]; full=poly(im,L); im.put(full,col((0,0,0)))
        im.put(im.mask(lambda d:d.line(L+[L[0]],fill=255,width=int(SS*w),joint='curve')),c)
    if kind in('sundaybest','almanac'):
        k=.0 if kind=='sundaybest' else -.040; c=col((190,196,206)); 
        for i in range(12):
            b0,b1=(.345,.437)
            for o in ((-.0096,.0096) if i==0 else (0,)): im.put(poly(im,[ (lambda r,s:(C+N*(r*math.sin(i*math.pi/6)+(s+o)*math.cos(i*math.pi/6)),C+N*(-r*math.cos(i*math.pi/6)+(s+o)*math.sin(i*math.pi/6))))(r,s) for r,s in ((b0,-.0028),(b1,-.0028),(b1,.0028),(b0,.0028))]),c,.62)
        if kind=='almanac':
            e,_k=moonphase(*date); y=.216; q=Img((0,0,0)); engraved(q,0,y,.070,e); im.a+=q.a*.50*(q.a.max(-1)>.36)[...,None]
        ol(ah,dauph(*((.262,.056) if kind=='sundaybest' else (.236,.052))),c); ol(am,dauph(*((.440,.040) if kind=='sundaybest' else (.396,.038))),c)
    if kind=='enamel':
        c=col((206,204,196))
        for i in range(12):
            if i!=6: 
                im.put(roman(im,ROM[i],i*30,.335,.428,.0044,.0036,False),c,.74)
        ol(ah,leaf(.262,.052),col((120,164,250)),1.9); ol(am,leaf(.448,.040),col((120,164,250)),1.9)
    if kind=='drawingboard':
        c=col((226,170,140)); im.put(ring(im,0,0,.394,.0034),c,.5); im.put(ring(im,0,0,.234,.0034),c,.5); im.put(ticks(im,[i*30 for i in range(12) if i%3],.246,.394,.0036),c,.55)
        for i,t in ((0,'12'),(3,'3'),(9,'9')):
            x,y=.312*math.sin(i*math.pi/6),-.312*math.cos(i*math.pi/6); im.put(text(im,t,'josefin-sans-latin-300',.125,x,y,-.002),c,.75)
        ol(ah,lance(.232,.036),col((236,214,200)),1.8); ol(am,lance(.444,.028),col((236,214,200)),1.8)
    if kind=='nightlight':
        n,p=lumebits(im,'jost-latin-400',.008)
        im.put(n,GLOW,.62); im.put(p,GLOW,.62)
        for a,L,w in (() if BARE else ((ah,.258,.060),(am,.440,.044))):
            q=poly(im,[(C+N*(rr*math.sin(math.radians(a))+ww*math.cos(math.radians(a))),C+N*(-rr*math.cos(math.radians(a))+ww*math.sin(math.radians(a)))) for rr,ww in ((.075,-w*.155),(L*.80,-w*.30),(L*.945,0),(L*.80,w*.30),(.075,w*.155))])
            im.put(gaussian_filter(q,SS*3)>.02,col((0,0,0))); im.put(q,GLOW,.8)
        im.a+=gaussian_filter(im.a,(SS*5,SS*5,0))*.18
    return im.out()
ALL=dict(sundaybest=heirloom,enamel=enamel,drawingboard=sector,nightlight=lume,gibbous=moonface)
def bake(k,dial=None):
    o=os.environ['OUT']; nm={'sundaybest':'sundaybest'}.get(k,k)+('-'+dial if dial and dial not in('silver',) else '')
    im=ALL[k](dial) if dial else ALL[k](); im.save(o+nm+'.webp',quality=92,method=6)
    if eng.PROUD:
        m=np.clip(np.max(np.stack(eng.PROUD),0),0,1); a=Image.fromarray((m*255).astype(np.uint8)).resize((W,W),Image.LANCZOS); p=im.convert('RGB'); p.putalpha(a); p.save(o+nm+'-up.webp',quality=92,method=6)
    if not dial or dial=='silver': A=aod({'gibbous':'almanac'}.get(k,k)); A.save(o+k+'-aod.webp',quality=90,method=6)
if __name__=='__main__':
    if sys.argv[1]=='--png': ALL[sys.argv[3]](*sys.argv[4:]).save(sys.argv[2])   # one finish as it goes on the watch (gen_classic.py)
    else: bake(*sys.argv[1:])
