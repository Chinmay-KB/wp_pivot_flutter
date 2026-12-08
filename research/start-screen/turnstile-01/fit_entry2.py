exec(open(__import__('sys').argv[1]+'/fit_entry.py').read().split("def total")[0].replace("obs=[]","obs=[]"), globals()) if False else None
import math, json, sys
src=open(sys.argv[1]+'/fit_entry.py').read()
exec(src.split("def best")[0])
def best(o,h,d,cx):
    _,t,xl,xr,hl,hr,_=o; x0,x1=R[t]; bv=(1e18,None,None)
    for k in range(-120,21):
        th=math.radians(k*0.5)
        for zz in range(0,41):
            z=-zz*0.0125*d  # depth push, fraction of d
            def P(x):
                a=x-h; X=h+a*math.cos(th); Z=a*math.sin(th)+z
                s=d/(d-Z); return cx+(X-cx)*s, s
            A=P(x0);B=P(x1)
            e=(A[0]-xl)**2+(B[0]-xr)**2+(H0*A[1]-hl)**2+(H0*B[1]-hr)**2
            if e<bv[0]: bv=(e,k*0.5,zz*0.0125)
    return bv
def total(h,d,cx): return sum(best(o,h,d,cx)[0] for o in obs)
res=[]
for h in (-96,0,240,480,600):
    for cx in (240,400,480):
        for d in (1500,2500):
            res.append((total(h,d,cx),h,d,cx)); 
res.sort(); print(res[:6])
e,h,d,cx=res[0]
for o in obs:
    b=best(o,h,d,cx); print(o[0],'t=%.0f'%o[6],'theta=%.1f depth=%.3f err=%.1f'%(b[1],b[2],math.sqrt(b[0]/4)))
