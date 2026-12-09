"""Fits for the People cell turn and the Cycle slide (see ../people-wide-and-transitions.md).

usage: python fit_transitions.py <capture-runs-dir> <out-dir> flip|cycle

<capture-runs-dir> holds live_tiles_people_wide_flips-01 and
live_tiles_photos_wide-01. Pure Python plus Pillow. Run from a scratch
directory; nothing is written into the repository.
"""
import csv, json, math, os, sys
from PIL import Image, ImageChops

X0, Y0, CW, CH = 24, 278, 72, 70          # People wide tile, 6 x 3 cells
H = 70.0
D = 210.0                                  # Cycle slide distance (tile height)


def easing(exponent):
    """Silverlight ExponentialEase, EaseOut (what SilverlightEasing.exponential does)."""
    den = 1 - math.exp(-exponent)
    return lambda x: (1 - math.exp(-exponent * x)) / den


def cubic(a, b, c, d):
    def f(x):
        if x <= 0: return 0.0
        if x >= 1: return 1.0
        lo, hi = 0.0, 1.0
        for _ in range(30):
            m = (lo + hi) / 2
            if 3*a*m*(1-m)**2 + 3*c*(1-m)*m*m + m**3 < x: lo = m
            else: hi = m
        m = (lo + hi) / 2
        return 3*b*m*(1-m)**2 + 3*d*(1-m)*m*m + m**3
    return f


def mid_ms(r): return (float(r['capture_start_ms']) + float(r['capture_end_ms'])) / 2


# ---- flip ------------------------------------------------------------------
def flip_events(root, out):
    cache = os.path.join(out, 'flip_heights.json')
    sess = os.path.join(root, 'live_tiles_people_wide_flips-01')
    if not os.path.exists(cache):
        frames = []
        for r in csv.DictReader(open(os.path.join(sess, 'frames.csv'))):
            if not r['saved_png']: continue
            im = Image.open(os.path.join(sess, 'frames', r['saved_png'])).convert('RGB')
            cells = []
            for rr in range(3):
                for c in range(6):
                    cx = X0 + c*CW + CW//2
                    cells.append(sum(im.getpixel((cx, Y0 + rr*CH + k)) != (0, 0, 0) for k in range(CH)))
            frames.append((mid_ms(r), cells))
        json.dump(frames, open(cache, 'w'))
    frames = json.load(open(cache))
    events = []
    for c in range(18):
        run = []
        for i, (t, cells) in enumerate(frames):
            if cells[c] < 68: run.append(i)
            elif run:
                if len(run) >= 6 and min(frames[j][1][c] for j in run) < 25:
                    lo, hi = max(0, run[0]-2), min(len(frames), run[-1]+6)
                    pts = [(frames[j][0], frames[j][1][c]) for j in range(lo, hi)]
                    events.append([(t - pts[0][0], h) for t, h in pts])
                run = []
    return events


def flip_cost(events, model, step=6):
    """rms px over events; model(tau) -> height (px); one free phase per event."""
    tot = n = 0
    for pts in events:
        first = next((t for t, h in pts if h < 68), pts[0][0])
        best = 1e18
        phi = first - 800
        while phi <= first + 30:
            s = sum((model(t - phi) - h) ** 2 for t, h in pts)
            best = min(best, s); phi += step
        tot += best; n += len(pts)
    return math.sqrt(tot / n)


def single_model(T, E):
    def m(tau):
        if tau <= 0 or tau >= T: return H
        return H * abs(math.cos(math.pi * E(tau / T)))
    return m


def current_model():
    eo, ei = cubic(.42, 0, 1, 1), cubic(0, 0, .58, 1)
    def m(tau):
        if tau <= 0 or tau >= 400: return H
        th = (math.pi/2) * (eo(tau/200) if tau < 200 else 1 - ei((tau-200)/200))
        return H * abs(math.cos(th))
    return m


def run_flip(root, out):
    ev = flip_events(root, out)
    print('turns', len(ev))
    print('current model (400 ms, ease-in then ease-out halves): %.2f px' % flip_cost(ev, current_model()))
    train = [e for i, e in enumerate(ev) if i % 3]; test = [e for i, e in enumerate(ev) if i % 3 == 0]
    print('exponent  T(ms)  rms_all  rms_train  rms_heldout')
    rows = []
    for e in (3, 4, 5, 6):
        for T in range(500, 1201, 50):
            rows.append((flip_cost(train, single_model(T, easing(e))), e, T))
    for e in (3, 4, 5, 6):
        c, _, T = min(r for r in rows if r[1] == e)
        m = single_model(T, easing(e))
        print('%d  %d  %.2f  %.2f  %.2f' % (e, T, flip_cost(ev, m), c, flip_cost(test, m)))
    best = min(rows)
    print('best on train: exponent %d T %d' % (best[1], best[2]))


# ---- cycle -----------------------------------------------------------------
STARTS = [5.5, 17.8, 30.1, 42.4, 54.7, 67.0, 79.3, 91.6, 103.9, 116.3, 128.5, 140.8, 153.1, 165.4]


def seams(root, out):
    cache = os.path.join(out, 'cycle_seams.json')
    if os.path.exists(cache): return json.load(open(cache))
    sess = os.path.join(root, 'live_tiles_photos_wide-01')
    rows = [r for r in csv.DictReader(open(os.path.join(sess, 'frames.csv'))) if r['saved_png']]
    T = [mid_ms(r) for r in rows]
    tile = lambda i: Image.open(os.path.join(sess, 'frames', rows[i]['saved_png'])).convert('L').crop((100, 600, 440, 810))
    def mad(a, b, n):
        h = ImageChops.difference(a.crop((0, 0, a.width, n)), b.crop((0, 0, b.width, n))).histogram()
        return sum(i*c for i, c in enumerate(h)) / max(sum(h), 1)
    res = []
    for s0 in STARTS:
        R = tile(min(range(len(T)), key=lambda i: abs(T[i] - (s0*1000 + 1300))))
        ev = []
        for i in (i for i, t in enumerate(T) if s0*1000 - 250 <= t <= s0*1000 + 900):
            F = tile(i); best = None
            for s in range(0, 205, 2):
                n = 210 - s
                if n < 12: break
                m = mad(F.crop((0, s, F.width, 210)), R, n)
                if best is None or m < best[0]: best = (m, s)
            ev.append((T[i] - s0*1000, best[1], round(best[0], 1)))
        res.append(ev)
    json.dump(res, open(cache, 'w'))
    return res


def cycle_cost(evs, T, E, step=4):
    tot = n = 0
    for pts in evs:
        best = 1e18
        for phi in range(-150, 200, step):
            s = 0
            for t, v in pts:
                x = (t - phi) / T
                m = D if x <= 0 else (0 if x >= 1 else D * (1 - E(x)))
                s += (m - v) ** 2
            best = min(best, s)
        tot += best; n += len(pts)
    return math.sqrt(tot / n)


def run_cycle(root, out):
    evs = [[(t, s) for t, s, m in ev if m < 35 and not (s == 0 and m > 40) and t > -50] for ev in seams(root, out)]
    print('slides', len(evs))
    print('current model (300 ms ease-out): %.2f px' % cycle_cost(evs, 300, cubic(0, 0, .58, 1)))
    train = [e for i, e in enumerate(evs) if i % 3]; test = [e for i, e in enumerate(evs) if i % 3 == 0]
    print('exponent  T(ms)  rms_all  rms_train  rms_heldout')
    rows = [(cycle_cost(train, T, easing(e)), e, T) for e in (4, 5, 6, 7, 8) for T in range(400, 1001, 50)]
    for e in (4, 5, 6, 7, 8):
        c, _, T = min(r for r in rows if r[1] == e)
        print('%d  %d  %.2f  %.2f  %.2f' % (e, T, cycle_cost(evs, T, easing(e)), c, cycle_cost(test, T, easing(e))))
    b = min(rows); print('best on train: exponent %d T %d' % (b[1], b[2]))


if __name__ == '__main__':
    root, out, which = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    {'flip': run_flip, 'cycle': run_cycle}[which](root, out)
