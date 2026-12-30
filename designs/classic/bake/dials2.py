from dials import *
import eng
GREEN=[(0,(3,16,13)),(.25,(8,36,29)),(.5,(18,64,51)),(.75,(44,108,87)),(1,(128,188,164))]
SLATE=[(0,(12,13,15)),(.25,(30,32,36)),(.5,(56,59,65)),(.75,(100,104,111)),(1,(186,190,197))]
YGOLD=[(0,(82,58,16)),(.25,(128,94,28)),(.55,(178,136,50)),(.8,(228,192,104)),(1,(255,244,200))]
CREAM=col((240,234,216)); RED=col((226,74,44)); LAPIS=col((24,46,120))
def track(im,c,minor=.0030,major=.0060,r0=.452,r1=.471):
    im.put(ticks(im,[i*6 for i in range(60) if i%5],r0,r1,minor),c,.9); im.put(ticks(im,[i*30 for i in range(12)],r0-.004,r1,major),c,.97)
def relief(im,m,stops,h=.0044,ang=0,soft=1.6):
    """a numeral cut from metal: stands off the dial, its shoulders rounded"""
    eng.PROUD.append(m); im.shadow(m,h*COT,h*.42,.46); im.a*=(1-.38*gaussian_filter(m,.0016*N))[...,None]
    hgt=np.sqrt(np.clip(gaussian_filter(m,SS*soft)*2-1,0,1)); gy,gx=np.gradient(gaussian_filter(hgt,SS*.8)); g=SS*1.5
    nx,ny=-gx*g,-gy*g; nz=1/np.sqrt(1+nx*nx+ny*ny); im.put(m,tone(env(nx*nz,ny*nz,nz,2.4,.20)*.92+.10,stops))
def subdial(im,x,y,r,floor,depth,rim,op=.45):
    m=disc(im,x,y,r); im.put(m,floor); recess(im,m,depth,op); q=((X-x)*Lx+(Y-y)*Ly)/r/math.cos(EL)
    im.put(np.clip(ring(im,x,y,r+.0016,.0056),0,1),tone(.60-.30*q,rim))
def well(im,x,y,r,floor,depth,op=.60):
    """a dial sunk with no ring round it: its shade on the light's side, and a hair of light along the edge that faces it"""
    m=disc(im,x,y,r); im.put(m,floor); recess(im,m,depth,op); q=((X-x)*Lx+(Y-y)*Ly)/r/math.cos(EL)
    im.a=im.a+(1-im.a)*(np.clip(ring(im,x,y,r+.0008,.0026),0,1)*np.clip(-q,0,1)*.55)[...,None]
def arc(a0,a1,x=0,y=0):
    t=(np.degrees(np.arctan2(X-x,-(Y-y)))-a0)%360; return (t<=(a1-a0)%360).astype(np.float32)
# ---- travel: an emerald dial, gold on it, and a second zone on a 24-hour ring let into its middle
EMERALD=[(0,(1,16,10)),(.25,(2,42,28)),(.5,(4,80,56)),(.75,(16,132,94)),(1,(76,196,150))]
SEA_NIGHT=[(0,(2,7,24)),(.25,(5,24,66)),(.5,(12,50,120)),(.75,(34,98,188)),(1,(110,166,236))]
PALE=[(0,(74,54,26)),(.25,(134,104,58)),(.55,(196,164,104)),(.8,(240,218,166)),(1,(255,248,226))]      # pale gold
RHOD=[(0,(34,38,42)),(.25,(104,110,116)),(.55,(176,182,186)),(.8,(236,239,240)),(1,(255,255,255))]    # steel, polished bright
def level(c):
    """a metal in the 32 levels a colour the screen keeps, so its faces come out smooth, not dithered (gen_classic.sixteen)"""
    return np.round(np.clip(c,0,1)*31)/31
def wedge(im,ang,r0,r1,foot,top,stops,off=0,h=.0070,tilt=33):
    """a marker that narrows toward the middle: a roof along it, a slope at each end, light running along it, and a long soft shadow"""
    a=math.radians(ang); ux,uy=math.sin(a),-math.cos(a); px,py=math.cos(a),math.sin(a); n,w=foot/2,top/2
    P=lambda r,s:(C+N*(r*ux+(s+off)*px),C+N*(r*uy+(s+off)*py))
    full=poly(im,[P(r0,-n),P(r1,-w),P(r1,w),P(r0,n)]); eng.PROUD.append(full)
    im.shadow(full,h*COT,h*.55,.60); im.a*=(1-.45*gaussian_filter(full,.0020*N))[...,None]
    g=np.clip(((X*ux+Y*uy)-r0)/(r1-r0),0,1)
    def face(pts,v): im.put(poly(im,pts),level(tone(np.clip(v*1.25+.05+.10*(g-.5),0,1),stops)))
    face([P(r0,-n),P(r1,-w),P(r1-w,0),P(r0+n,0)],facet(ang,tilt,-1)); face([P(r0,n),P(r1,w),P(r1-w,0),P(r0+n,0)],facet(ang,tilt,1))
    face([P(r1,-w),P(r1,w),P(r1-w,0)],facet(ang-90,tilt,1)); face([P(r0,-n),P(r0,n),P(r0+n,0)],facet(ang+90,tilt,1))
def bezel(im,stops,r=.4865,h=.013,op=.55):
    """a polished ring round the dial: it shades the dial as eng.edge does, and flashes in two places, as a turned thing does"""
    k=h*COT; sx,sy=X+Lx/math.cos(EL)*k,Y+Ly/math.cos(EL)*k
    im.a*=(1-op*smooth(r-.012,r+.003,np.hypot(sx,sy)))[...,None]
    c=np.cos(TH-AZ); t=.20+.62*np.abs(c)**5*np.where(c>0,1,.72)+.16*np.abs(np.sin(TH-AZ))**10
    im.put(smooth(r-.0008,r+.0008,R),level(tone(t,stops))); im.put(smooth(r+.0042,r+.0058,R),level(tone(t*.55+.02,stops)))
    im.put(np.clip(ring(im,0,0,r+.0007,.0016),0,1),level(tone(np.clip(t+.30,0,1),stops)),.8)
    im.a*=(1-smooth(.4945,.4975,R))[...,None]                    # its own soft edge, inside the screen's hard one
def travel(dial='green'):
    D,M={'green':(EMERALD,PALE),'blue':(SEA_NIGHT,RHOD)}[dial]; im=Img((0,0,0)); eng.PROUD.clear()
    toward=(X*Lx+Y*Ly)/math.cos(EL)                              # how far toward the light
    # the light on it: bright in the middle, near black at the edge, most on the side away from the light
    fall=(1+.25*smooth(.60,1.02,R/.485)*(.75*toward/.485-.55))*(1.16-.60*smooth(.12,.50,R)); fall=np.clip(fall,0,2)[...,None]
    base=.12-.03*(R*2)**2+.05*(1-smooth(0,.3,R)); b=base+.68*sunray(31,8,.055)
    im.a=tone(b,D)*fall
    # its middle turned in fine circles: a groove's near wall is dark where its far one is bright
    r0,r1,at=.250,.322,.286; groove=.05*np.sin(R*2*np.pi/.0100)*(.85*toward/(R+1e-4)+.15)
    im.put(smooth(r0+.0005,r0-.0005,R),tone(base+.68*sunray(31,8,.016)+groove,D)*fall)
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.454,.469,.0032),level(shade(.72,M)*.94))
    for i in range(12):
        a=i*math.pi/6; hub(im,.0072,M,.0035,.4615*math.sin(a),-.4615*math.cos(a))
        if i==0: [wedge(im,0,.345,.437,.0088,.0176,M,off=o) for o in(-.0118,.0118)]
        else: wedge(im,i*30,.345,.437,.0098,.0195,M)
    # the ring: the dial's own rays, let in a little, lighter by day and darker by night, a polished lip to each side
    m=np.clip(disc(im,0,0,r1)-disc(im,0,0,r0),0,1); day=arc(90,270); ink=level(shade(.66,M))
    im.put(m*day,tone(b+.07,D)); im.put(m*(1-day),tone(b*.70-.10,D)); recess(im,m,.0065,.55)
    for r_,s_ in((r0,1),(r1,-1)):
        e=np.clip(toward/r_*s_,-1,1); im.put(np.clip(ring(im,0,0,r_,.0034),0,1),tone(np.clip(.5+.45*e,0,1),M),.35+.55*np.clip(.5+.5*e,0,1))
    for i,t in((0,'24'),(6,'6'),(12,'12'),(18,'18')):
        a=i*math.pi/12; im.put(text(im,t,'marcellus-latin-400',.062,at*math.sin(a),-at*math.cos(a),.001),ink)
    im.put(ticks(im,[i*15 for i in range(24) if i%6 and i%2==0],at-.0144,at+.0144,.0044),level(ink*.92))
    im.put(ticks(im,[i*15 for i in range(24) if i%2 and i not in(1,23,11,13)],at-.0050,at+.0050,.0040),ink,.65)
    bezel(im,M); return im.out()
# ---- ivory: for a gold watch and a shirt cuff
def ivory(m='gold'):
    im=Img((248,243,231)); eng.PROUD.clear(); g=gaussian_filter(np.random.default_rng(41).standard_normal((N,N)).astype(np.float32),SS*.6); im.a*=(1+.0045*g/g.std())[...,None]
    im.a*=(1-.05*(X*Lx+Y*Ly)/-math.cos(EL)*-1)[...,None]; im.a*=(1-.05*smooth(.2,.5,R))[...,None]; mk=YGOLD if m=='gold' else STEELD
    track(im,INK,.0028,.0056)
    for i in range(12):
        if i in(0,6): a=i*math.pi/6; relief(im,text(im,'12' if i==0 else '6','marcellus-latin-400',.150,.366*math.sin(a),-.366*math.cos(a),-.002),mk)
        else: baton(im,i*30,.342,.434,.0165,mk)
    edge(im,YGOLD if m=='gold' else STEEL,r=.4915,op=.30); return im.out()
# ---- regulator: hours above, minutes round the edge, seconds below
def regulator(dial='silver'):
    D={'silver':SILVER,'slate':SLATE}[dial]; k=0 if dial=='silver' else -.42
    im=Img((0,0,0)); eng.PROUD.clear(); g=gaussian_filter(np.random.default_rng(51).standard_normal((N,N)).astype(np.float32),SS*.55)
    D=ICE if dial=='silver' else D; im.a=tone(.76+k-.07*(X*Lx+Y*Ly)/math.cos(EL)*2+.012*g/g.std()-.20*smooth(.10,.50,R),D); bk=INK if dial=='silver' else col((236,238,241)); f='old-standard-tt-latin-400'
    P_=np.zeros((N,N),np.float32)
    for m in [ring(im,0,0,.473,.0022),ring(im,0,0,.451,.0022),ticks(im,[i*6 for i in range(60)],.451,.473,.0030),ticks(im,[i*30 for i in range(12)],.446,.473,.0088)]: P_=np.maximum(P_,m)
    for i in range(12):
        a=i*math.pi/6; P_=np.maximum(P_,text(im,str(i*5 or 60),f,.0690,.398*math.sin(a),-.398*math.cos(a),.0005))
    im.put(P_,bk)
    y,r=-.196,.163; subdial(im,0,y,r,tone(.44+k*.95+(.46 if dial=='silver' else .30)*rings(53,7,.028,0,y,3000),D),.0056,STEEL)
    for i in range(12):
        a=i*math.pi/6
        if i%3==0: im.put(text(im,str(i or 12),f,.0750,.1190*math.sin(a),y-.1190*math.cos(a),-.001),bk)
        else: im.put(disc(im,.136*math.sin(a),y-.136*math.cos(a),.0058),bk)
    y,r=.200,.105; subdial(im,0,y,r,tone(.44+k*.95+(.46 if dial=='silver' else .30)*rings(55,7,.028,0,y,3000),D),.0052,STEEL)
    im.put(ticks(im,[i*6 for i in range(60) if i%5],.084,.095,.0024,0,y),bk,.8); im.put(ticks(im,[i*30 for i in range(12)],.076,.095,.0050,0,y),bk); im.put(ring(im,0,y,.095,.0020),bk,.85)
    edge(im,STEEL); return im.out()
# ---- chronograph: slate, with three silver registers
REG=((-.205,0),(.205,0),(0,.205)); RR=.106
def chronograph(dial='slate'):
    """the small dials have their scales; their hands, their pictures and the steps' goal are the watch's (faces/threedials/Registers.mc)"""
    dark=dial=='slate'; im=Img((0,0,0)); eng.PROUD.clear(); wt=col((236,238,241)); mk=STEEL if dark else STEELD
    im.a=tone(.22+.44*sunray(61,8,.018)-.05*(R*2)**2,SLATE) if dark else tone(.43+.50*sunray(61,8,.020)-.09*(R*2)**2,SILVER); track(im,wt if dark else INK)
    for i in range(12):
        if i==0: [baton(im,0,.345,.437,.0128,mk,off=o) for o in(-.0096,.0096)]
        else: baton(im,i*30,.345 if i%3 else .356,.437,.0132,mk)
    for j,(x,y) in enumerate(REG):
        fl=tone(.02+.17*rings(63+j,7,.03,x,y,3000),SLATE)
        if dark: well(im,x,y,RR,fl,.0062)                                 # dark in dark, the ring was one thing too many
        else: subdial(im,x,y,RR,fl,.0052,STEEL,.55); im.put(np.clip(ring(im,x,y,RR+.0014,.0052),0,1),tone(.74+.16*((X-x)*Lx+(Y-y)*Ly)/RR/math.cos(EL)*-1,mk))
       
        # open scales, 240 degrees, with the picture of what is measured in the gap below
        lo=np.clip(ring(im,x,y,.0905,.0130),0,1)
        if j==0: im.put(lo*arc(72,120,x,y),RED,.95)                       # heart rate: the hard end
        if j==1: im.put(lo*arc(240,288,x,y),RED,.95)                      # battery: the last fifth
        im.put(ticks(im,[-120+24*i for i in range(11)],.082,.097,.0034,x,y),wt,.85); im.put(ticks(im,[-120,0] if j==2 else [-120,0,120],.074,.097,.0066,x,y),wt)
    edge(im,STEEL); return im.out()
# ---- diver: Night Swim's water is in water.py; here, what it looks like asleep
import water
SEA=col((116,190,255))
def caps(im,g=0,k=1):
    """its hour marks' lights, for the picture of it asleep"""
    M=water.MARKS; o=np.zeros((N,N),np.float32); a,b,w,f,t=M['twin']
    for ang,r0,r1,h,off in [(0,a,b,w,-t),(0,a,b,w,t)]+[(i*30,*M['one'][:3],0) for i in range(1,12)]: o=np.maximum(o,water.cov(water.away(ang,r0+f+h,r1-f-h,off)[0],h*k+g))
    return o
def aod2(k):
    im=Img((0,0,0)); c=col((190,196,206))
    def bat(rng=range(12),r0=.345,r1=.437,c=c,op=.62):
        for i in rng:
            for o in((-.0096,.0096) if i==0 else(0,)):
                a=i*math.pi/6; P=lambda r,s:(C+N*(r*math.sin(a)+(s+o)*math.cos(a)),C+N*(-r*math.cos(a)+(s+o)*math.sin(a))); im.put(poly(im,[P(r0,-.0028),P(r1,-.0028),P(r1,.0028),P(r0,.0028)]),c,op)
    if k=='secondhome':
        bat(); g=col((150,196,176)); [im.put(np.clip(ring(im,0,0,r,.0034),0,1),g,.55) for r in(.232,.318)]
        for i,t in((0,'24'),(6,'6'),(12,'12'),(18,'18')): a=i*math.pi/12; im.put(text(im,t,'jost-latin-400',.0660,.275*math.sin(a),-.275*math.cos(a),.001),g,.8)
    if k=='cufflink':
        g=col((232,204,136)); bat([1,2,3,4,5,7,8,9,10,11],.342,.434,g,.72)
        for i in(0,6): a=i*math.pi/6; im.put(text(im,'12' if i==0 else '6','marcellus-latin-400',.150,.366*math.sin(a),-.366*math.cos(a),-.002),g,.72)
    if k=='clockmaker':
        for i in range(12): a=i*math.pi/6; im.put(text(im,str(i*5 or 60),'old-standard-tt-latin-400',.0740,.398*math.sin(a),-.398*math.cos(a),.0005),c,.8)
        im.put(ring(im,0,-.196,.163,.0036),c,.6)
        for i in range(12):
            a=i*math.pi/6
            if i%3==0: im.put(text(im,str(i or 12),'old-standard-tt-latin-400',.0800,.1190*math.sin(a),-.196-.1190*math.cos(a),-.001),c,.85)
            else: im.put(disc(im,.136*math.sin(a),-.196-.136*math.cos(a),.0050),c,.7)
    if k=='threedials':
        bat()
    if k=='nightswim':
        im.put(caps(im,-.004),SEA,.46); im.put(ticks(im,[i*30 for i in range(12)],.436,.466,.0060),SEA,.4); im.a+=gaussian_filter(im.a,(SS*5,SS*5,0))*.16
    return im.out()
ALL.update(secondhome=travel,cufflink=ivory,clockmaker=regulator,threedials=chronograph,nightswim=water.sea)
def solar(paint='cream'):
    """Nightlight for a memory-in-pixel screen: 64 colours, no greys between (gen_classic.py cuts it to them)"""
    im=Img((0,0,0)); eng.PROUD.clear(); im.put(ticks(im,[i*6 for i in range(60) if i%5],.449,.473,.0058),col((170,170,170))); n,p=lumebits(im,'jost-latin-600',.0160)
    im.put(np.clip(n+p,0,1),col({'cream':(255,255,170),'ice':(170,255,255)}[paint])); return im.out()
ALL.update(brightside=solar)
def bake2(k,d=None):
    o=os.environ['OUT']; nm=k+('-'+d if d and d!='gold' else ''); im=ALL[k](d) if d else ALL[k](); im.save(o+nm+'.webp',quality=92,method=6)
    if eng.PROUD and k!='clockmaker':
        m=np.clip(np.max(np.stack(eng.PROUD),0),0,1); a=Image.fromarray((m*255).astype(np.uint8)).resize((W,W),Image.LANCZOS); p=im.convert('RGB'); p.putalpha(a); p.save(o+nm+'-up.webp',quality=92,method=6)
    if not d and k!='drawingboard': 
        A=aod2(k); A.save(o+k+'-aod.webp',quality=90,method=6); print(k,'aod lit %.1f'%lit(A))
if __name__=='__main__':
    if sys.argv[1]=='--turned': water.turned(*sys.argv[3:]).save(sys.argv[2])       # a hand's picture (Night Swim)
    elif sys.argv[1]=='--png': ALL[sys.argv[3]](*sys.argv[4:]).save(sys.argv[2])   # one finish as it goes on the watch (gen_classic.py): any dial's, dials.py's too
    else: bake2(*sys.argv[1:])
