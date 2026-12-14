# Ray-traced Schwarzschild black hole with a thin accretion disk, as a seamless loop.
# uv run --with numpy --with scipy --with pillow blackhole.py OUTDIR [--still]
import sys, numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
out=sys.argv[1]; still='--still' in sys.argv
W,H,SS=400,240,4; N,MS=100,60         # frames, ms per frame
w,h=W*SS,H*SS
# lengths in Schwarzschild radii; camera slightly above the disk plane, a little rolled
D,INC,ROLL,FOV=26.0,np.radians(81.5),np.radians(-7),0.42
RIN,ROUT=2.6,9.5
x=(np.arange(w)+.5-w/2)/w*2*FOV; y=-(np.arange(h)+.5-h/2)/w*2*FOV
X,Y=np.meshgrid(x,y); X,Y=X*np.cos(ROLL)-Y*np.sin(ROLL),X*np.sin(ROLL)+Y*np.cos(ROLL)
cam=np.array([D*np.sin(INC),0,D*np.cos(INC)]); fw=-cam/D; rt=np.array([0,1.,0]); up=np.cross(rt,fw); up*=np.sign(up[2])
d=(fw[None]+X.ravel()[:,None]*rt+Y.ravel()[:,None]*up); d/=np.linalg.norm(d,axis=1)[:,None]
p=np.repeat(cam[None],d.shape[0],0); h2=(np.cross(p,d)**2).sum(1)
alive=np.arange(len(p)); hits=[]       # (pixel, r, phi, doppler)
for step in range(1400):
    r=np.linalg.norm(p,axis=1); dt=np.clip(r*0.035,0.012,0.6)[:,None]
    acc=lambda q:-1.5*h2[:,None]*q/(np.linalg.norm(q,axis=1)[:,None]**5)
    v=d+acc(p)*dt/2; q=p+v*dt; d2=v+acc(q)*dt/2
    c=np.where(p[:,2]*q[:,2]<0)[0]
    if len(c):
        f=(p[c,2]/(p[c,2]-q[c,2]))[:,None]; hp=p[c]+f*(q[c]-p[c]); rr=np.hypot(hp[:,0],hp[:,1]); k=(rr>RIN)&(rr<ROUT)
        c,hp,rr=c[k],hp[k],rr[k]; ph=np.arctan2(hp[:,1],hp[:,0])
        beta=np.sqrt(.5/np.maximum(rr-1,.3)); dirn=d2[c]/np.linalg.norm(d2[c],axis=1)[:,None]
        toward=-(dirn[:,0]*-np.sin(ph)+dirn[:,1]*np.cos(ph))   # gas velocity along the line to the camera
        g=np.sqrt(1-1/rr)*np.sqrt(1-beta**2)/(1-beta*toward); hits.append((alive[c],rr,ph,g))
    p,d=q,d2; r=np.linalg.norm(p,axis=1); keep=(r>1.02)&~((r>D*1.1)&((p*d).sum(1)>0))
    p,d,h2,alive=p[keep],d[keep],h2[keep],alive[keep]
    if not len(p): break
print('crossings',sum(len(a[0]) for a in hits))
rng=np.random.default_rng(7); n=rng.normal(size=(96,1024))
tex=sum(a*(lambda z:z/z.std())(gaussian_filter(n,s,mode=('nearest','wrap'))) for a,s in ((.5,(1.2,34)),(.35,(.8,14)),(.25,(2.5,60))))
tex=np.clip(.62+.30*tex,.06,1.7)
def look(rr,ph): return map_coordinates(tex,[(rr-RIN)/(ROUT-RIN)*95,(ph%(2*np.pi))/(2*np.pi)*1024],order=1,mode='grid-wrap')
idx=np.concatenate([a[0] for a in hits]); rr=np.concatenate([a[1] for a in hits]); ph=np.concatenate([a[2] for a in hits]); g=np.concatenate([a[3] for a in hits])
prof=(RIN/rr)**1.9*np.clip((rr-RIN)/.5,0,1)**.6*np.clip((ROUT-rr)/4.5,0,1)**1.3
base=prof*g**2.6*1.5; om=2.4*(RIN/rr)**1.5; T=N*MS/1000
ramp_x=np.array([0,.08,.25,.5,.8,1.2]); ramp=np.array([[0,0,0],[.075,.078,.085],[.33,.34,.36],[.70,.71,.73],[.93,.935,.94],[1,1,1]])   # white
# Speech-like loudness: syllables about four a second, in phrases with short pauses, looping
tt=np.arange(N)/N*2*np.pi
syl=.5+.5*np.sin(24*tt+1.3*np.sin(3*tt)+.8*np.sin(5*tt+1)); loud=.62+.38*np.sin(7*tt+.6)
phrase=np.clip(.5+1.6*np.sin(2*tt+.4+.5*np.sin(tt)),0,1)
voice=gaussian_filter((syl**1.3)*loud*phrase,.7,mode='wrap'); voice/=voice.max()
cy,cx=np.mgrid[0:H,0:W].astype(float)
def frame(i):
    t=i/N*T; u=i/N                     # two copies of the gas, one a loop older, cross-faded: no seam
    a,b=look(rr,ph-om*t),look(rr,ph-om*(t-T)+0); m=((1-u)*a+u*b); m=.62+(m-.62)/np.sqrt((1-u)**2+u**2)
    L=np.bincount(idx,weights=base*np.clip(m,.05,2),minlength=w*h).reshape(h,w)
    L=L.reshape(H,SS,W,SS).mean((1,3)); e=voice[i]; z=.90+.11*e      # it swells and flares as it speaks
    L=map_coordinates(L,[(cy-H/2)/z+H/2,(cx-W/2)/z+W/2],order=1)*(.62+.85*e); glow=gaussian_filter(L,5)*.30+gaussian_filter(L,16)*.22
    S=1.25*(1-np.exp(-(L+glow)*1.15))
    ed=np.minimum(np.minimum(np.arange(W),np.arange(W)[::-1])[None]/26,np.minimum(np.arange(H),np.arange(H)[::-1])[:,None]/26); S=S*np.clip(ed,0,1)**1.2
    return Image.fromarray((np.stack([np.interp(S,ramp_x,ramp[:,c]) for c in range(3)],-1)*255).round().clip(0,255).astype('uint8'))
if still: frame(0).resize((1200,720)).save(out+'/preview.png')
else:
    fr=[frame(i) for i in range(N)]
    fr[0].save(out+'/blackhole.webp',save_all=True,append_images=fr[1:],duration=MS,loop=0,quality=82,method=4)
