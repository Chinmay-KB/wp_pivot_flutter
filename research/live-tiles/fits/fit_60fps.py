"""Fits of the People cell turn and the Cycle slide from the 60 fps WP8.1 captures
(see ../people-wide-and-transitions.md, sections 5 and 6).

    python fit_60fps.py slide  <runs dir> <work dir> [--score FAMILY:PARAM:T_MS ...]
    python fit_60fps.py people <runs dir> <work dir> [--events N] [--score FAMILY:PARAM:T_MS ...]
    python fit_60fps.py people-height <runs dir> <work dir>

<runs dir> holds capture/live_tiles_photos_wide_60fps-01 and
capture/live_tiles_people_wide_60fps-01 (capture.mkv, photos_slides.json,
people_turns.json). Frames are decoded into <work dir> (about 1 GB, not for
the repository). Needs numpy, ffmpeg and ffprobe on PATH (or FFMPEG_DIR), and
wpfidelity importable (PYTHONPATH=tools/wpfidelity from the repository root).
Writes nothing into the repository.

Every number comes from the same chain:
1. decode the tile region of the video (ddagrab, 2:1 downscaled, so phone px =
   2 x capture px; fits report phone px);
2. measure per frame: the slide's seam (how far the old image has moved up,
   found by matching its rows against the last frame before the slide), or the
   turning cell's upper and lower edges (sub-pixel, from the row brightness);
3. fit with `wpfidelity.track` (vsync clock: one phase per event and a tick
   assignment per frame, which absorbs the emulator's skipped ticks), with
   some events held out, or score a frozen shape on events not used to fit it.
Frames are only ever scored against the exact events they were not fitted on
when a hold-out is named.
"""
import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import types

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'tools', 'wpfidelity'))
from wpfidelity import track as T          # noqa: E402
from wpfidelity.easing import ease          # noqa: E402

SLIDE = 'live_tiles_photos_wide_60fps-01'
PEOPLE = 'live_tiles_people_wide_60fps-01'
TICK = 1000 / 60.0


def tool(name):
    d = os.environ.get('FFMPEG_DIR')
    return os.path.join(d, name) if d else (shutil.which(name) or name)


def decode(runs, work, name, x, y, w, h):
    """Tile region of every frame as uint8 (n, h, w, 3), and the frame times in seconds."""
    cache = os.path.join(work, name + '_frames.npy')
    if os.path.exists(cache):
        return np.load(cache, mmap_mode='r'), np.load(os.path.join(work, name + '_pts.npy'))
    video = os.path.join(runs, 'capture', name, 'capture.mkv')
    pts = subprocess.run([tool('ffprobe'), '-v', 'error', '-select_streams', 'v', '-show_entries', 'frame=pts_time',
                          '-of', 'csv=p=0', video], capture_output=True, text=True, check=True).stdout.split()
    raw = subprocess.run([tool('ffmpeg'), '-v', 'error', '-i', video, '-vf', f'crop={w}:{h}:{x}:{y}', '-f', 'rawvideo',
                          '-pix_fmt', 'rgb24', '-fps_mode', 'passthrough', '-'], capture_output=True, check=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)
    pts = np.array([float(p) for p in pts])
    np.save(cache, frames)
    np.save(os.path.join(work, name + '_pts.npy'), pts)
    return np.load(cache, mmap_mode='r'), pts


def parse_score(items):
    out = []
    for s in items or []:
        fam, param, ms = s.split(':')
        out.append((fam, {} if not param or param == '-' else dict(kv.split('=') for kv in param.split(',')), float(ms)))
    return [(f, {k: float(v) for k, v in p.items()}, t) for f, p, t in out]


# ------------------------------------------------------------------------------------------------ slide
def seam_track(frames, pts, slides):
    """Per slide, per frame: how far the outgoing image has moved up, in capture px (0..105)."""
    N, C0, X0 = 105, 12.0, 46         # tile rows; reward per matched row; skip the "Photos" label at the left

    def gray(i):
        return np.asarray(frames[i][:, X0:, :], dtype=float).mean(axis=2)

    def rowerr(a, b):
        return np.abs(a - b).mean(axis=1)

    out = []
    for k, e in enumerate(slides):
        s0 = e['start_frame']
        pre = gray(s0 - 2)                               # the old image at rest
        idx = list(range(s0 - 2, s0 + 36))
        S = np.zeros((len(idx), N + 1))
        for j, i in enumerate(idx):
            f = gray(i)
            for s in range(N):                           # rows 0..N-s-1 of the frame are old rows s..N-1
                S[j, s] = (rowerr(f[:N - s], pre[s:]) - C0).sum()
        V = S.copy()
        back = np.zeros(S.shape, int)
        for j in range(1, len(idx)):                     # the seam only moves up: monotone path
            arg, best = np.zeros(N + 1, int), 0
            for sv in range(N + 1):
                if V[j - 1][sv] <= V[j - 1][best]:
                    best = sv
                arg[sv] = best
            V[j] = S[j] + np.minimum.accumulate(V[j - 1])
            back[j] = arg
        path = [int(np.argmin(V[-1]))]
        for j in range(len(idx) - 1, 0, -1):
            path.append(int(back[j][path[-1]]))
        path = path[::-1]
        rec = []
        for j, i in enumerate(idx):
            s = float(path[j])
            if path[j] < N - 3:                          # sub-pixel: shift the old frame by a fraction of a row
                f, best = gray(i), (1e9, 0.0)
                for d in np.arange(-0.9, 0.91, 0.1):
                    sd = path[j] + d
                    lo = int(math.floor(sd))
                    if sd < 0 or sd > N - 3 or N - lo - 2 < 3:
                        continue
                    m = N - lo - 2
                    w = sd - lo
                    err = rowerr(f[:m], (1 - w) * pre[lo:lo + m] + w * pre[lo + 1:lo + 1 + m]).mean()
                    if err < best[0]:
                        best = (err, d)
                s += best[1]
            rec.append((float(pts[i]), s))
        out.append(rec)
    return out


def slide_repeats(runs, work):
    frames, pts = decode(runs, work, SLIDE, 12, 247, 216, 105)
    slides = json.load(open(os.path.join(runs, 'capture', SLIDE, 'photos_slides.json')))
    rep = {}
    for k, rec in enumerate(seam_track(frames, pts, slides)):
        s = np.array([r[1] for r in rec])
        first = int(np.argmax(s > 1.0))                 # from the first moving frame
        last = int(np.argmax(s >= 104.95)) if (s >= 104.95).any() else len(s) - 1
        rid = 'r%02d' % (k + 1)
        rep[rid] = [T.Observation(t_ms=rec[j][0] * 1000.0, repeat=rid, index=j - first, height=105.0, front=float(s[j]),
                                  face='front') for j in range(first, last + 1)]
    return rep


def frozen(kind, spec, reps, fam_name, params, T_ms, shared_extra, onset):
    fam = T.family(fam_name)
    fit = types.SimpleNamespace(family=fam, clock='vsync', shared={'T': T_ms, **params, **shared_extra})
    tot = n = 0
    for rid, fr in reps.items():
        try:
            r = T._fit_local(kind, fit, rid, fr, spec, onset(fr))
        except Exception:
            continue
        tot += r['rms_px'] ** 2 * len(fr)
        n += len(fr)
    return 2 * math.sqrt(tot / n) if n else float('nan')          # phone px


def run_slide(runs, work, scores):
    reps = slide_repeats(runs, work)
    allobs = [o for fr in reps.values() for o in fr]
    onset = lambda fr: fr[0].t_ms - 40
    extra = {'f_start': 0.0, 'f_end': 105.0, 'tile_height': 105.0}
    spec0 = T.TrackSpec(kind='slide', region=(0, 0, 216, 105), holdout=(), outlier_px=3.0, timestamp_sigma_ms=4.0)
    fams = ('ExponentialEase/EaseOut', 'PowerEase/EaseOut', 'CubicEase/EaseOut', 'QuarticEase/EaseOut',
            'QuinticEase/EaseOut', 'CircleEase/EaseOut', 'SineEase/EaseOut', 'BackEase/EaseOut', 'cubic-bezier')
    for hold in [('r02', 'r06'), ('r03', 'r07'), ('r05', 'r08')]:
        spec = T.TrackSpec(kind='slide', region=(0, 0, 216, 105), families=fams, holdout=hold, outlier_px=3.0,
                           timestamp_sigma_ms=4.0)
        rep = T.fit_track(allobs, spec)
        print('rejected:', [r['id'] for r in rep['repeats'] if r['rejected']], ' hold-out', hold,
              '-> held-out rms (phone px):', [round(h['rms_px'] * 2, 2) for h in rep['holdout']])
        for f in rep['families'][:5]:
            print('   %-26s train rms %.2f  T=%6.1f  %s' % (f['family'], f['rms_px'] * 2, f['duration_ms'], {
                k: round(v, 3) for k, v in f['easing'].items() if k not in ('type', 'mode')}))
        b = rep['best']
        print('   best %s: t10 %.0f t50 %.0f t90 %.0f span %.0f ms' % (b['family'], b['t10_ms'], b['t50_ms'], b['t90_ms'],
                                                                      b['span_10_90_ms']))
    for fam, params, ms in scores or [('ExponentialEase/EaseOut', {'Exponent': 6.0}, 650.0), ('CubicEase/EaseOut', {}, 320.0)]:
        print('frozen %s %s %.0f ms: rms %.2f phone px over all %d slides' % (
            fam, params, ms, frozen('slide', spec0, reps, fam, params, ms, extra, onset), len(reps)))


# ------------------------------------------------------------------------------------------------ people
CW, CH = 36, 35                                         # one cell, capture px (6 x 3 cells; 72 x 70 phone px)


def edges(cell):
    """(upper, lower) edge of the visible face in a cell, sub-pixel, capture px; None when thinner than 1.5 px."""
    lum = cell[:, 8:28, :].astype(float).max(axis=2).mean(axis=1)
    on = np.where(lum > 10.0)[0]
    if len(on) < 2:
        return None
    a, b = on[0], on[-1]
    if b - a < 2:
        return float(a), float(b + 1)
    return (a + (1 - min(1, lum[a] / max(lum[a + 1], 1e-6))), b + min(1, lum[b] / max(lum[b - 1], 1e-6)))


def people_events(runs, work):
    frames, pts = decode(runs, work, PEOPLE, 12, 139, 216, 105)
    turns = json.load(open(os.path.join(runs, 'capture', PEOPLE, 'people_turns.json')))
    keep = []
    for k, tr in enumerate(turns):
        if any(o is not tr and abs(o['cell'][0] - tr['cell'][0]) <= 1 and abs(o['cell'][1] - tr['cell'][1]) <= 1
               and o['t0'] < tr['t1'] + 0.35 and o['t1'] > tr['t0'] - 0.1 for o in turns):
            continue                                    # an adjacent cell turns at the same time: not a single cell
        keep.append(k)
    events = []
    for k in keep:
        tr = turns[k]
        r, c = tr['cell']
        lo, hi = max(0, tr['start_frame'] - 3), min(len(pts) - 1, tr['end_frame'] + 40)
        cells = [np.asarray(frames[i, r * CH:(r + 1) * CH, c * CW:(c + 1) * CW]) for i in range(lo, hi + 1)]
        ed = [edges(x) for x in cells]
        h = [(e[1] - e[0]) if e else 0.0 for e in ed]
        i_min = int(np.argmin(h))
        j = next((j for j in range(i_min, len(h)) if h[j] >= 34.9), len(h) - 4)
        if any(x < 33 for x in h[next((q for q in range(i_min, len(h)) if h[q] >= 34.4), len(h)):]):
            continue                                    # a second turn in the window
        sl = slice(0, min(len(h), j + 4))
        events.append({'k': k, 'cell': (r, c), 'pts': [float(pts[i]) for i in range(lo, hi + 1)][sl], 'edges': ed[sl],
                       'h': np.array(h[sl]), 'i_min': i_min})
    return events


def to_observations(events, tag='e'):
    reps, ids = {}, []
    for n, e in enumerate(events):
        rid = '%s%03d' % (tag, n)
        ids.append(rid)
        reps[rid] = []
        for j, (t, ed) in enumerate(zip(e['pts'], e['edges'])):
            face = 'front' if j < e['i_min'] else ('back' if j > e['i_min'] else None)
            if ed is None or ed[1] - ed[0] < 1.5:
                reps[rid].append(T.Observation(t_ms=t * 1000, repeat=rid, index=j, height=0.0, face=face))
            else:
                reps[rid].append(T.Observation(t_ms=t * 1000, repeat=rid, index=j, height=ed[1] - ed[0], upper=ed[0],
                                               lower=ed[1], face=face))
    return reps, ids


def run_people(runs, work, n_events, scores):
    events = people_events(runs, work)
    print(len(events), 'clean single-cell turns')
    fit_ev = events[::8][:n_events]
    reps, ids = to_observations(fit_ev)
    hold = tuple(ids[i] for i in range(0, len(ids), 4))
    spec = T.TrackSpec(kind='flip', region=(0, 0, CW, CH), families=('ExponentialEase/EaseOut', 'PowerEase/EaseOut'),
                       start=0.0, end=180.0, holdout=hold, outlier_px=3.0, timestamp_sigma_ms=4.0)
    rep = T.fit_track([o for fr in reps.values() for o in fr], spec)
    print('fit on %d turns (hold-out %s): held-out rms %s phone px' % (len(ids), hold, [round(h['rms_px'] * 2, 2) for h in rep['holdout']]))
    for f in rep['families']:
        print('  %-26s rms %.2f  T=%.0f  %s' % (f['family'], f['rms_px'] * 2, f['duration_ms'], {
            k: round(v, 2) for k, v in f['easing'].items() if k not in ('type', 'mode')}))
    b = rep['best']
    print('  best: t10 %.0f t50 %.0f t90 %.0f ms' % (b['t10_ms'], b['t50_ms'], b['t90_ms']))
    # scoring on other turns (frozen shape, one phase per turn)
    other, _ = to_observations(events[1::4][:30], 'o')
    spec0 = T.TrackSpec(kind='flip', region=(0, 0, CW, CH), start=0.0, end=180.0, holdout=(), outlier_px=3.0,
                        timestamp_sigma_ms=4.0)
    extra = {'k': 0.0, 'top': 0.0, 'height': 35.11, 'width': 100.0}
    onset = lambda fr: next(o.t_ms for o in fr if o.upper is not None and o.height < 34.0) - 60
    for fam, params, ms in scores or [('ExponentialEase/EaseOut', {'Exponent': 4.0}, 800.0),
                                      ('ExponentialEase/EaseOut', {'Exponent': 3.5}, 745.0),
                                      ('ExponentialEase/EaseOut', {'Exponent': 4.0}, 845.0)]:
        print('frozen %s %s %.0f ms: rms %.2f phone px on %d other turns' % (
            fam, params, ms, frozen('flip', spec0, other, fam, params, ms, extra, onset), len(other)))


# ------------------------------------------------------------------------------------------------ people, by height
def exp_curve(n):
    den = 1 - math.exp(-n)
    return lambda x: np.where(x <= 0, 0.0, np.where(x >= 1, 1.0, (1 - np.exp(-n * np.clip(x, 0, 1))) / den))


def tick_times(pts):
    return np.round((np.asarray(pts) - pts[0]) / (TICK / 1000)) * TICK


def event_cost_tol(t, y, model, t0s, lam):
    """min over the start time t0 and a tick offset (-1, 0, +1) per frame, with a penalty lam per change of offset."""
    offs = np.array([-1.0, 0.0, 1.0]) * TICK
    tau = t[None, :, None] + offs[None, None, :] - t0s[:, None, None]
    c = (model(tau) - y[None, :, None]) ** 2
    V = c[:, 0, :].copy()
    for j in range(1, len(t)):
        V = c[:, j, :] + np.minimum(V, V.min(axis=1, keepdims=True) + lam)
    return float(V.min(axis=1).min())


def run_people_height(runs, work):
    events = people_events(runs, work)
    H = 35.0
    data = [(tick_times(e['pts']), e['h']) for e in events]

    def rms(n, T_ms, subset):
        f = exp_curve(n)
        model = lambda tau: H * np.abs(np.cos(np.pi * f(tau / T_ms)))
        tot = cnt = 0
        for t, h in subset:
            i = int(np.argmax(h < 34.5)) if (h < 34.5).any() else 0
            tot += event_cost_tol(t, h, model, np.arange(t[i] - 200, t[i] + 20, 1.0), 1.0)
            cnt += len(h)
        return 2 * math.sqrt(tot / cnt)                 # phone px

    train = [d for i, d in enumerate(data) if i % 3 != 0]
    hold = [d for i, d in enumerate(data) if i % 3 == 0]
    print('%d turns; shapes scored with one phase per turn and a tick offset (-1, 0, +1) per frame' % len(data))
    for n, ms in [(3, 670), (3.5, 745), (4, 800), (4, 845), (5, 1030), (6, 1225)]:
        print('exp %-3s T=%4d ms: all %.2f  held-out third %.2f phone px' % (n, ms, rms(n, ms, data), rms(n, ms, hold)))
    # landmarks relative to edge-on, model-independent
    def cross(t, h, level, after):
        for i in range(after, len(h) - 1):
            a, b = h[i], h[i + 1]
            if (a - level) * (b - level) <= 0 and a != b:
                return t[i] + (level - a) / (b - a) * (t[i + 1] - t[i])
        return float('nan')

    lm = {k: [] for k in ('down90', 'up10', 'up50', 'up90', 'up986')}
    for t, h in data:
        i = int(np.argmin(h))
        if h[i] > 4 or not h[0] > 0.9 * H:
            continue
        d = [(t[j], h[j]) for j in range(i) if 3 < h[j] < 25]
        u = [(t[j], h[j]) for j in range(i + 1, len(h)) if 3 < h[j] < 14]
        if len(d) < 3 or len(u) < 3:
            continue
        pd = np.polyfit([x[0] for x in d], [x[1] for x in d], 1)
        pu = np.polyfit([x[0] for x in u], [x[1] for x in u], 1)
        te = (-pd[1] / pd[0] - pu[1] / pu[0]) / 2
        lm['down90'].append(te - cross(t, h, 0.9 * H, 0))
        for key, lvl in (('up10', .1), ('up50', .5), ('up90', .9), ('up986', .986)):
            lm[key].append(cross(t, h, lvl * H, i) - te)
    for k, v in lm.items():
        v = np.array(v)
        v = v[~np.isnan(v)]
        print('landmark %-6s n=%d median %6.1f  p10 %6.1f  p90 %6.1f ms (before / after edge-on)' % (
            k, len(v), np.median(v), *np.percentile(v, [10, 90])))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('mode', choices=['slide', 'people', 'people-height'])
    ap.add_argument('runs')
    ap.add_argument('work')
    ap.add_argument('--events', type=int, default=15)
    ap.add_argument('--score', action='append', help='FAMILY:PARAM=VALUE:T_MS, e.g. ExponentialEase/EaseOut:Exponent=4:845')
    a = ap.parse_args()
    os.makedirs(a.work, exist_ok=True)
    if a.mode == 'slide':
        run_slide(a.runs, a.work, parse_score(a.score))
    elif a.mode == 'people':
        run_people(a.runs, a.work, a.events, parse_score(a.score))
    else:
        run_people_height(a.runs, a.work)


if __name__ == '__main__':
    main()
