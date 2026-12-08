import math
# (name, rest x0, x1(excl right edge pixel+1), obs xl, xr+1, left height, right height)
R={'office':(246,345),'music':(246,345),'onenote':(357,456),'xbox':(357,456)}
obs=[('r02f13 office','office',119,193,111,116),('r02f13 music','music',223,324,103,105),
     ('r03f12 office','office',239,331,101,101),('r03f12 onenote','onenote',332,437,107,108),
     ('r01f13 office','office',238,327,101,101),('r01f13 xbox','xbox',352,455,102,102),
     ('ie f18 office','office',200,297,106,109),('ie f19 music','music',187,282,107,111)]
H0=99.0
def proj(x,h,d,cx,th):
    a=x-h; X=h+a*math.cos(th); Z=a*math.sin(th); s=d/(d-Z); return cx+(X-cx)*s, s
def best(o,h,d,cx):
    _,t,xl,xr,hl,hr=o; x0,x1=R[t]; bestv=None
    for k in range(0,181):
        th=math.radians(k*0.5)
        a,sl=proj(x0,h,d,cx,th); b,sr=proj(x1,h,d,cx,th)
        if sl<=0 or sr<=0: continue
        e=(a-xl)**2+(b-xr)**2+(H0*sl-hl)**2+(H0*sr-hr)**2
        if bestv is None or e<bestv[0]: bestv=(e,k*0.5)
    return bestv
def total(h,d,cx): return sum(best(o,h,d,cx)[0] for o in obs)
cand=[]
for h in range(-400,241,20):
    for d in (300,400,500,600,700,800,1000,1200,1500,2000,3000):
        for cx in (0,120,240,360,480):
            cand.append((total(h,d,cx),h,d,cx))
cand.sort(); print('coarse top', cand[:5])
e,h,d,cx=cand[0]
for step in (10,5,2,1):
    improved=True
    while improved:
        improved=False
        for dh,dd,dc in ((step,0,0),(-step,0,0),(0,step*10,0),(0,-step*10,0),(0,0,step*4),(0,0,-step*4)):
            v=total(h+dh,d+dd,cx+dc)
            if v<e: e,h,d,cx=v,h+dh,d+dd,cx+dc; improved=True
print('fit h=%s d=%s cx=%s rss=%.1f'%(h,d,cx,e))
for o in obs: print(o[0], 'theta=%.1f'%best(o,h,d,cx)[1], 'err=%.1f'%math.sqrt(best(o,h,d,cx)[0]/4))
# compare hypotheses
for label,hh,dd,cc in (('toolkit-like per-tile hinge? (n/a) page h=-0.2*480',-96,d,cx),('h=0 (screen edge)',0,d,cx),('h=24 (content edge)',24,d,cx)):
    print(label, 'rss=%.1f'%total(hh,dd,cc))
print('--- constrained')
for cx in (240,460):
    for h in (-96,-111):
        row=[]
        for d in (500,700,800,900,1000,1200,1500,2000,3000,5000,10000):
            row.append('%d:%.0f'%(d,total(h,d,cx)))
        print('cx',cx,'h',h,' '.join(row))
best2=min(((total(h,d,240),h,d) for h in range(-200,41,8) for d in range(400,3001,100)))
print('best with cx=240',best2)
