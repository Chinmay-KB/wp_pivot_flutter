import sys, os, csv, glob, json
from PIL import Image
sys.setrecursionlimit(10000)
trial=sys.argv[1]
fr=sorted(glob.glob(os.path.join(trial,'frames','*.png')))
times={int(r['frame']):float(r['capture_start_ms']) for r in csv.DictReader(open(os.path.join(trial,'frames.csv')))}
def load(f): return Image.open(f).convert('RGB')
rest=load(fr[0]); W,H=rest.size; px=rest.load()
TOP=40
lit=lambda c: max(c)>40
seen=[[False]*W for _ in range(H)]; rects=[]
for y in range(TOP,H):
    for x in range(W):
        if seen[y][x] or not lit(px[x,y]): continue
        st=[(x,y)]; seen[y][x]=True; x0=x1=x; y0=y1=y; n=0
        while st:
            a,b=st.pop(); n+=1
            x0=min(x0,a);x1=max(x1,a);y0=min(y0,b);y1=max(y1,b)
            for c,d in ((a+1,b),(a-1,b),(a,b+1),(a,b-1)):
                if TOP<=d<H and 0<=c<W and not seen[d][c] and lit(px[c,d]): seen[d][c]=True; st.append((c,d))
        if n>1500: rects.append((x0,y0,x1,y1))
rects.sort(key=lambda r:(r[1],r[0]))
res=[]
for r in rects:
    x0,y0,x1,y1=r; pts=[(x,y) for y in range(y0+4,y1-3,3) for x in range(x0+4,x1-3,3)]
    ref=[px[p] for p in pts]; onset=gone=None
    for f in fr[1:]:
        i=int(os.path.basename(f)[:-4]); q=load(f).load()
        same=sum(1 for p,c in zip(pts,ref) if sum(abs(u-v) for u,v in zip(q[p],c))<40)/len(pts)
        if onset is None and same<0.9: onset=i
        if onset is not None and gone is None and same<0.15: gone=i
    res.append(dict(rect=r,onset=onset,t_on=times.get(onset),gone=gone,t_gone=times.get(gone)))
for x in res: print(x)
