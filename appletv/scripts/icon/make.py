"""Makes the app icon and the Top Shelf pictures.

    python make.py            renders with Blender, then writes the asset catalog
    python make.py --keep     uses the last render again

Four layers: the background, the stars, the 62½ with its ring, and the marigold. Apple TV moves them
apart when a thumb slides on the remote, and rounds the corners itself.
"""
import json, os, random, subprocess, sys
import cv2, numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); WORK=os.path.join(HERE,'build'); os.makedirs(WORK,exist_ok=True)
OUT=os.path.join(HERE,'..','..','app','Channel62TV','Assets.xcassets')
BLENDER=os.environ.get('BLENDER',r'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe')
W,H=2560,1536
if '--keep' not in sys.argv:
    for what in ('digits','marigold'):
        subprocess.run([BLENDER,'-b','--factory-startup','-P',os.path.join(HERE,'scene.py'),'--',what,str(W),str(H),'72',os.path.join(WORK,what+'.png'),'0.955'],check=True,stdout=subprocess.DEVNULL)
def back(W,H,cx=.5,cy=.47):
    y,x=np.mgrid[0:H,0:W].astype(np.float32); u=(x/W-cx)*W/H; v=y/H-cy
    c=lambda h:np.array([int(h[i:i+2],16) for i in (1,3,5)],np.float32)
    d=np.sqrt(u*u*.55+v*v*1.25)[...,None]
    k=np.clip(d/.92,0,1); k=k*k*(3-2*k)
    img=c('#5B1FC4')*(1-k)+c('#12062F')*k
    img+=c('#C81E8C')*.42*np.exp(-((v-.55)**2/.045+u*u/1.1))[...,None]            # the test card's magenta, rising from below
    img+=c('#2A7BFF')*.16*np.exp(-((v+.52)**2/.05+(u+.3)**2/.7))[...,None]
    g=np.zeros((H,W),np.float32); step=H/8                                              # the test card's grid, barely there
    for i in range(-9,int(W/step)+9):
        X=W/2+i*step
        if 0<=X<W: cv2.line(g,(int(X),0),(int(X),H),1,max(1,H//768),cv2.LINE_AA)
    for i in range(-5,6):
        Y=H/2+i*step
        if 0<=Y<H: cv2.line(g,(0,int(Y)),(W,int(Y)),1,max(1,H//768),cv2.LINE_AA)
    img+=(g*(1-k[...,0]*.55)*13)[...,None]*np.array([.8,.7,1.])
    img+=np.random.default_rng(62).normal(0,.8,img.shape)                               # no banding
    return np.clip(img,0,255).astype(np.uint8)
def stars(W,H,n=34,seed=5,keep=None):
    S=3; r=random.Random(seed); a=np.zeros((H,W,4),np.float32); pts=[]
    for i in range(4000):
        if len(pts)>=n: break
        x,y=r.uniform(.05,.95)*W,r.uniform(.06,.94)*H
        if keep is not None and keep[int(y),int(x)]>0: continue
        if any((x-p)**2+(y-q)**2<(H*.10)**2 for p,q in pts): continue
        pts.append((x,y)); big=len(pts)%6==0; R=H*(r.uniform(.013,.018) if big else r.uniform(.0028,.0062)); col=np.array(r.choice([(255,255,255),(255,240,170),(180,235,255)]),np.float32)
        pad=int(R*7)+4; x0,y0=int(x)-pad,int(y)-pad; t=np.zeros((2*pad*S,2*pad*S),np.uint8); o=np.array([(x-x0)*S,(y-y0)*S])
        if big:
            ang=r.uniform(-.3,.3); p=[o+R*S*(1 if j%2==0 else .43)*np.array([np.sin(ang+j*np.pi/5),-np.cos(ang+j*np.pi/5)]) for j in range(10)]
            cv2.fillPoly(t,[np.round(np.array(p)*16).astype(int)],255,cv2.LINE_AA,4)
        else: cv2.circle(t,tuple(np.round(o*16).astype(int)),int(R*S*16),255,-1,cv2.LINE_AA,4)
        t=cv2.resize(t,(2*pad,2*pad),interpolation=cv2.INTER_AREA).astype(np.float32)/255
        m=np.maximum(t*r.uniform(.75,1),cv2.GaussianBlur(t,(0,0),R*1.3)*.75)
        ya,yb,xa,xb=max(0,y0),min(H,y0+2*pad),max(0,x0),min(W,x0+2*pad); m=m[ya-y0:yb-y0,xa-x0:xb-x0]
        q=a[ya:yb,xa:xb]; a[ya:yb,xa:xb,:3]=np.where((m>q[...,3])[...,None],col,q[...,:3]); a[ya:yb,xa:xb,3]=np.maximum(q[...,3],m)
    return a
def over(b,f):                       # both straight RGBA float, colours 0..255, alpha 0..1
    A=f[...,3:]+b[...,3:]*(1-f[...,3:]); C=(f[...,:3]*f[...,3:]+b[...,:3]*b[...,3:]*(1-f[...,3:]))/np.maximum(A,1e-6); return np.concatenate([C,A],-1)
def load(f):
    i=cv2.imread(f,cv2.IMREAD_UNCHANGED).astype(np.float32)/65535; i=i[...,[2,1,0,3]]; i[...,:3]*=255; return i
def save(f,a,opaque=False):
    a=np.concatenate([a[...,:3],a[...,3:]*255],-1) if not opaque else a[...,:3]
    a=np.clip(np.round(a),0,255).astype(np.uint8); cv2.imwrite(f,a[...,[2,1,0,3]] if not opaque else a[...,::-1],[cv2.IMWRITE_PNG_COMPRESSION,9])
def shadow(alpha,dx,dy,blur,strength,color=(10,2,40)):
    m=cv2.warpAffine(alpha,np.float32([[1,0,dx],[0,1,dy]]),alpha.shape[::-1]); m=cv2.GaussianBlur(m,(0,0),blur)*strength
    return np.dstack([np.full_like(m,c) for c in color]+[m])
def shrink(a,w,h):
    p=a.copy(); p[...,:3]*=p[...,3:]; p=cv2.resize(p,(w,h),interpolation=cv2.INTER_AREA); p[...,:3]/=np.maximum(p[...,3:],1e-6); return p

D,M=(load(os.path.join(WORK,n+'.png')) for n in ('digits','marigold'))
ones=lambda w,h:np.ones((h,w),np.float32)
B=np.dstack([back(W,H).astype(np.float32),ones(W,H)])
near=cv2.dilate((D[...,3]+M[...,3]>.02).astype(np.uint8),np.ones((61,61),np.uint8))
fall=shadow(M[...,3],10,18,14,.45); fall[...,3]*=D[...,3]                  # the flower's shadow lies only on the ring
number=over(D,fall); number[...,3]=D[...,3]
layers=[('Marigold',M),('Number',number),('Stars',over(stars(W,H,keep=near),shadow(D[...,3],22,40,26,.55))),('Back',B)]      # front to back

INFO={'author':'xcode','version':1}
def write(folder,data):
    os.makedirs(folder,exist_ok=True)
    with open(os.path.join(folder,'Contents.json'),'w',newline='\n') as f: json.dump({**data,'info':INFO},f,indent=2); f.write('\n')
def stack(name,sizes):
    top=os.path.join(OUT,'App Icon & Top Shelf Image.brandassets',name+'.imagestack')
    write(top,{'layers':[{'filename':n+'.imagestacklayer'} for n,_ in layers]})
    for n,a in layers:
        folder=os.path.join(top,n+'.imagestacklayer'); write(folder,{}); images=[]
        for scale,(w,h) in sizes.items():
            file=f'{n.lower()}@{scale}.png'; os.makedirs(os.path.join(folder,'Content.imageset'),exist_ok=True)
            save(os.path.join(folder,'Content.imageset',file),shrink(a,w,h),n=='Back'); images.append({'filename':file,'idiom':'tv','scale':scale})
        write(os.path.join(folder,'Content.imageset'),{'images':images})
stack('App Icon',{'1x':(400,240),'2x':(800,480)})
stack('App Icon - App Store',{'1x':(1280,768)})

def shelf(name,w,h):
    """The number in the middle, marigolds out of focus around it."""
    a=np.dstack([back(w,h).astype(np.float32),ones(w,h)]); a=over(a,stars(w,h,n=60,seed=9))
    def lay(p,x,y):
        q=np.zeros_like(a); y0,x0=int(y-p.shape[0]/2),int(x-p.shape[1]/2); ya,yb,xa,xb=max(0,y0),min(h,y0+p.shape[0]),max(0,x0),min(w,x0+p.shape[1])
        q[ya:yb,xa:xb]=p[ya-y0:yb-y0,xa-x0:xb-x0]; return q
    ys,xs=np.where(M[...,3]>.01); f=np.pad(M[ys.min():ys.max()+1,xs.min():xs.max()+1],((60,60),(60,60),(0,0)))
    r=random.Random(62)
    for i,(x,y,size,blur) in enumerate([(.045,.90,.62,9),(.15,1.02,.42,5),(.10,.10,.24,12),(.225,.93,.22,2.5),(.955,.12,.40,11),(.93,.93,.70,8),(.835,1.03,.40,4),(.775,.95,.20,2),(.87,.22,.16,3)]):
        k=size*h/ (f.shape[0]-120); p=f.copy(); p[...,:3]*=p[...,3:]
        T=cv2.getRotationMatrix2D((p.shape[1]/2,p.shape[0]/2),r.uniform(0,360),1); p=cv2.warpAffine(p,T,(p.shape[1],p.shape[0]))
        p=cv2.resize(p,None,fx=k,fy=k,interpolation=cv2.INTER_AREA if k<1 else cv2.INTER_CUBIC); p=cv2.copyMakeBorder(p,60,60,60,60,cv2.BORDER_CONSTANT); p=cv2.GaussianBlur(p,(0,0),blur*h/1440)
        p=np.clip(p,0,None); p[...,:3]/=np.maximum(p[...,3:],1e-6); p[...,3]=np.clip(p[...,3],0,1); p[...,:3]=np.clip(p[...,:3],0,255); a=over(a,lay(p,x*w,y*h))
    s=h*.98/H; n=shrink(over(over(shadow(D[...,3],22,40,26,.6),number),M),int(W*s),int(H*s))
    a=over(a,lay(n,w*.5,h*.5)); folder=os.path.join(OUT,'App Icon & Top Shelf Image.brandassets',name+'.imageset'); os.makedirs(folder,exist_ok=True)
    for scale,k in (('2x',1),('1x',2)): cv2.imwrite(os.path.join(folder,f'shelf@{scale}.jpg'),np.clip(shrink(a,w//k,h//k)[...,2::-1],0,255).astype(np.uint8),[cv2.IMWRITE_JPEG_QUALITY,93])
    write(folder,{'images':[{'filename':f'shelf@{s}.jpg','idiom':'tv','scale':s} for s in ('1x','2x')]})
shelf('Top Shelf Image',3840,1440); shelf('Top Shelf Image Wide',4640,1440)
write(OUT,{})
write(os.path.join(OUT,'App Icon & Top Shelf Image.brandassets'),{'assets':[
  {'filename':'App Icon - App Store.imagestack','idiom':'tv','role':'primary-app-icon','size':'1280x768'},
  {'filename':'App Icon.imagestack','idiom':'tv','role':'primary-app-icon','size':'400x240'},
  {'filename':'Top Shelf Image Wide.imageset','idiom':'tv','role':'top-shelf-image-wide','size':'2320x720'},
  {'filename':'Top Shelf Image.imageset','idiom':'tv','role':'top-shelf-image','size':'1920x720'}]})
full=B
for n,a in reversed(layers[:-1]): full=over(full,a)
save(os.path.join(WORK,'icon.png'),shrink(full,1280,768),True)
print('written to',os.path.normpath(OUT))
