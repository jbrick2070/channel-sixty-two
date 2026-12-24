"""The 62½ of the test card as clean outlines, for the icon: python shapes.py writes shapes.json.

Units: half a pixel of a tracing of assets/source/channel62-testcard.jpg.
"""
import json, os, numpy as np, cv2
from scipy import ndimage as nd
K=8; W0,H0=1920,860; M=30
def bez(*p,n=60):
    p=[np.array(q,float) for q in p]; t=np.linspace(0,1,n)[:,None]
    if len(p)==4: return (1-t)**3*p[0]+3*(1-t)**2*t*p[1]+3*(1-t)*t*t*p[2]+t**3*p[3]
    return (1-t)**2*p[0]+2*(1-t)*t*p[1]+t*t*p[2]
def path(*parts): return np.concatenate([np.atleast_2d(np.array(q,float)) for q in parts])
def ell(cx,cy,rx,ry):
    a=np.linspace(0,2*np.pi,721)[:-1]; return np.stack([cx+rx*np.cos(a),cy+ry*np.sin(a)],1)
def six():
    stem=path([(446,101)],[(286,40)],bez((286,40),(150,268),(42,420),(42,567)),[(303,567)],[(380,470)],[(330,400)],[(284,331)])
    return [ell(303,567,261,238),stem],[ell(309,547,75,77)]
def two():
    k=.5523; cx,cy=868,290; ox,oy=265,250; ix,iy=77,80
    return [path(
      bez((cx-ox,cy),(cx-ox,cy-oy*k),(cx-ox*k,cy-oy),(cx,cy-oy)),bez((cx,cy-oy),(cx+ox*k,cy-oy),(cx+ox,cy-oy*k),(cx+ox,cy)),
      bez((cx+ox,cy),(cx+ox,382),(1094,428),(1040,500)),[(946,625)],[(1140,625)],[(1104,778)],[(648,778)],[(650,752)],
      bez((915,392),(936,364),(cx+ix,335),(cx+ix,288)),bez((cx+ix,288),(cx+ix,288-iy*k),(cx+ix*k,288-iy),(cx,288-iy)),
      bez((cx,288-iy),(cx-ix*k,288-iy),(cx-ix,288-iy*k),(cx-ix,288)),bez((cx-ix,288),(cx-ix,322),(cx-60,340),(797,371)),
      [(709,485)],bez((709,485),(645,440),(cx-ox,372),(cx-ox,cy)))],[]
def one(): return [path([(1424,84)],[(1424,424)],[(1346,438)],[(1346,196)],[(1290,217)],[(1270,152)])],[]
def slash(): return [path([(1678,96)],[(1732,101)],[(1345,766)],[(1291,761)])],[]
def small():
    p=two()[0][0]; return [(p-[603,40])*[.455,.463]+[1568,409]],[]
def mask(shape):
    global O
    a=np.vstack(shape[0]); O=a.min(0)-40; w,h=((a.max(0)+40-O)*K).astype(int)
    m=np.zeros((h,w),np.uint8)
    for polys,v in zip(shape,(1,0)):
        for p in polys: cv2.fillPoly(m,[np.round((p-O)*K*16).astype(int)],v,cv2.LINE_8,4)
    return m
def dist(m): return (cv2.distanceTransform(m,cv2.DIST_L2,5)-cv2.distanceTransform(1-m,cv2.DIST_L2,5))/K
def grow(m,r): return (dist(m)>-r).astype(np.uint8)
def soft(m,r): return grow(grow(grow(m,-r),2*r),-r)
def rings(m):
    ys,xs=np.where(m); y0,x0=max(0,ys.min()-9),max(0,xs.min()-9); m=m[y0:ys.max()+9,x0:xs.max()+9]
    cs,h=cv2.findContours(m,cv2.RETR_CCOMP,cv2.CHAIN_APPROX_NONE); out=[]
    for c,i in zip(cs,h[0]):
        p=c[:,0].astype(float)
        if len(p)<200: continue
        p=np.stack([nd.gaussian_filter1d(p[:,k],K*.55,mode='wrap') for k in (0,1)],1)
        # even steps along the line, about 3 pixels of the logo each
        d=np.r_[0,np.cumsum(np.hypot(*np.diff(np.vstack([p,p[:1]]),axis=0).T))]; n=int(d[-1]/K/2.5); u=np.linspace(0,d[-1],n,endpoint=False)
        q=np.vstack([p,p[:1]]); p=np.stack([np.interp(u,d,q[:,k]) for k in (0,1)],1)
        out.append({'hole':bool(i[3]>=0),'pts':((p+[x0,y0])/K+O).round(3).tolist()})
    return out
out={}
for name,shape in {'6':six(),'2':two(),'1':one(),'/':slash(),'s':small()}.items():
    big=name in '62'; m=mask(shape); f=soft(m,5 if big else 3); out[name]={'face':rings(f),'body':rings(soft(grow(f,19 if big else 15),6))}
json.dump(out,open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'shapes.json'),'w'))
