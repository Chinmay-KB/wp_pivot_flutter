import math, json, glob
R={'office':(246,345),'music':(246,345),'onenote':(357,456),'xbox':(357,456)}
REST={'music':(246,278),'xbox':(357,278),'office':(246,389),'onenote':(357,389)}
obs=[]
for r in (1,2,3):
    for l in open(f'{__import__("sys").argv[1]}/entry_r{r}.jsonl'):
        o=json.loads(l)
        if o['lt']>700: continue
        if (o['xl'],o['lt'])==REST[o['tile']] and o['xr']-o['xl']==98: continue
        if o['xr']-o['xl']<30: continue
        obs.append((f"r{r}f{o['frame']} {o['tile']}",o['tile'],o['xl'],o['xr']+1,o['lb']-o['lt']+1,o['rb']-o['rt']+1,o['t']))
H0=99.0
def proj(x,h,d,cx,th):
    a=x-h; X=h+a*math.cos(th); Z=a*math.sin(th)
    if Z>=d: return None
    s=d/(d-Z); return cx+(X-cx)*s, s
def best(o,h,d,cx):
    _,t,xl,xr,hl,hr,_=o; x0,x1=R[t]; bv=(1e18,None)
    for k in range(-180,181):
        th=math.radians(k*0.5); A=proj(x0,h,d,cx,th); B=proj(x1,h,d,cx,th)
        if not A or not B: continue
        e=(A[0]-xl)**2+(B[0]-xr)**2+(H0*A[1]-hl)**2+(H0*B[1]-hr)**2
        if e<bv[0]: bv=(e,k*0.5)
    return bv
def total(h,d,cx): return sum(best(o,h,d,cx)[0] for o in obs)
print(len(obs),'observations')
cand=sorted((total(h,d,cx),h,d,cx) for h in range(-400,481,40) for d in (800,1200,1600,2000,2500,3000,4000) for cx in (0,240,480))
print(cand[:6])
for h,d,cx in ((-96,2500,240),):
    print('exit model on entry rss',round(total(h,d,cx),1))
e,h,d,cx=cand[0]
for step in (20,10,5,2):
    imp=True
    while imp:
        imp=False
        for dh,dd,dc in ((step,0,0),(-step,0,0),(0,step*20,0),(0,-step*20,0),(0,0,step*4),(0,0,-step*4)):
            v=total(h+dh,d+dd,cx+dc)
            if v<e: e,h,d,cx=v,h+dh,d+dd,cx+dc; imp=True
print('entry fit h=%s d=%s cx=%s rss=%.1f n=%d'%(h,d,cx,e,len(obs)))
for o in obs: print(o[0],'t=%.0f'%o[6],'theta=%.1f'%best(o,h,d,cx)[1])
