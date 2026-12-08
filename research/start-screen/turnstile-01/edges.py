import sys, os, csv, glob, json
from PIL import Image
trial=sys.argv[1]
fr=sorted(glob.glob(os.path.join(trial,'frames','*.png')))
times={int(r['frame']):float(r['capture_start_ms']) for r in csv.DictReader(open(os.path.join(trial,'frames.csv')))}
rest=Image.open(fr[0]).convert('RGB'); rp=rest.load()
# non-accent tiles, inclusive rects at rest
tiles={'music':(246,278,344,376),'xbox':(357,278,455,376),'office':(246,389,344,487),'onenote':(357,389,455,487)}
col={k:rp[(r[0]+6,r[1]+6)] for k,r in tiles.items()}
def match(c,ref): return sum(abs(a-b) for a,b in zip(c,ref))<45
out=[]
for f in fr:
    i=int(os.path.basename(f)[:-4]); im=Image.open(f).convert('RGB'); p=im.load(); W,H=im.size
    for name,ref in col.items():
        # region of interest: generous box; separate the two greens by which side of x=350 the component's mass is
        rows={}
        for y in range(40,H):
            for x in range(0,W):
                if match(p[x,y],ref): rows.setdefault(y,[]).append(x)
        if name in('music','xbox'):
            # split by gap: take runs, assign by column centre relative to rest split
            sel={}
            for y,xs in rows.items():
                xs.sort(); runs=[[xs[0],xs[0]]]
                for x in xs[1:]:
                    if x<=runs[-1][1]+2: runs[-1][1]=x
                    else: runs.append([x,x])
                runs=[r for r in runs if r[1]-r[0]>=3]
                if not runs: continue
                if len(runs)>=2: r=runs[0] if name=='music' else runs[-1]
                else:
                    r=runs[0]
                    if (name=='music') != ((r[0]+r[1])/2 < 350.5): continue
                sel[y]=r
            rr=sel
        else:
            rr={}
            for y,xs in rows.items():
                if len(xs)>=4: rr[y]=[min(xs),max(xs)]
        if len(rr)<20: continue
        xl=min(v[0] for v in rr.values()); xr=max(v[1] for v in rr.values())
        L=[y for y,v in rr.items() if v[0]<=xl+1]; R=[y for y,v in rr.items() if v[1]>=xr-1]
        if len(L)<5 or len(R)<5: continue
        out.append(dict(frame=i,t=times[i],tile=name,xl=xl,xr=xr,lt=min(L),lb=max(L),rt=min(R),rb=max(R)))
for o in out:
    print(json.dumps(o))
