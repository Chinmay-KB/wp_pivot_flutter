"""Gate 1 for `wpfidelity track` (#128): synthetic captures with exact ground truth.

Pillow-synthetic, not Flutter renders: PLAN.md defines gate 1 as Flutter
renders of the marker art; this module is the device-free stand-in that
validates the *feature extractor and the fitter*. It shares the projection
code (`track.flip_corners`) with the fitter, so it cannot validate the
projection convention itself: that is gate 2's job (native calibration page).

Rendering model, per captured frame:
1. Marker art (`marker_face`) is warped onto the projected quad with an
   exact homography, supersampled `ss` times and box-reduced (true area
   anti-aliasing; horizontal edges are exact to 1/(2*ss) px).
2. RGB565 quantisation (device framebuffer), then the capture path: box
   downscale (`scale`) and Gaussian blur (`blur`), rounded to 8 bits.

Clock and timestamp model (see `PROFILES`):
- The shell renders on vsync ticks of period P = 16.67 ms. Tick n of repeat k
  is at host time t0_k + phase_k + n*P and shows animation local time
  phase_k + n*P (phase_k uniform in [0, P): random per repeat).
- Captures are irregular: interval = base * (1 + U(-jitter, +jitter)); the
  first capture has a random phase.
- A capture at host time c shows the latest tick at or before c - latency.
- The reported timestamp is c + N(0, timestamp_sigma): it differs from the
  true sample time, not only the intervals.
"""
from __future__ import annotations

import json
import math
import random
import statistics
from pathlib import Path

from . import track
from .errors import ToolError
from .track_fit import solve

FRAME = (480, 800)
TILE = (36.0, 200.0, 173.0, 173.0)          # medium tile, logical px (x, y, w, h)
REGION = (12, 176, 224, 224)                 # region of interest in logical px, multiples of 4
FRONT, BACK = 0, 255                         # B channel face code
P = track.FRAME_PERIOD_MS

PROFILES = {
    'emulator': {'interval_ms': 50.0, 'jitter': 0.2, 'timestamp_sigma_ms': 2.0, 'latency_ms': 35.0,
                 'scale': 1.0, 'blur': 0.0},
    'lumia': {'interval_ms': 1000.0 / 47.0, 'jitter': 0.25, 'timestamp_sigma_ms': 1.5, 'latency_ms': 60.0,
              'scale': 0.75, 'blur': 0.6, 'scaler': 'area'},
    # Stress profile: the same capture through Pillow's BOX resize, which weights whole input pixels by their
    # centres (not area-preserving: +-0.25 px periodic edge error at 0.75x). The real capture scaler is unknown.
    'lumia-box': {'interval_ms': 1000.0 / 47.0, 'jitter': 0.25, 'timestamp_sigma_ms': 1.5, 'latency_ms': 60.0,
                  'scale': 0.75, 'blur': 0.6, 'scaler': 'pillow-box'},
}

TRUTH = {
    'flip': {'family': 'ExponentialEase/EaseInOut', 'params': [3.0], 'duration_ms': 420.0, 'd': 700.0,
             'start': 0.0, 'end': 180.0, 'axis': 0.5},
    'slide': {'family': 'ExponentialEase/EaseOut', 'params': [5.0], 'duration_ms': 640.0},
}

GATE_FAMILIES = ('linear', 'SineEase/EaseInOut', 'CubicEase/EaseInOut', 'ExponentialEase/EaseIn',
                 'ExponentialEase/EaseOut', 'ExponentialEase/EaseInOut', 'PowerEase/EaseInOut')


def _pil():
    track._require_pillow()
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
    return Image, ImageDraw, ImageFilter, ImageFont


def marker_face(w: int, h: int, face_code: int, label: str = '') -> 'Image':
    """Generated marker art (never Microsoft art). R = 255 everywhere (coverage), B = face code, G = content.

    Corner fiducials (distinct G), a 4x4 numbered grid and a face label.
    """
    Image, ImageDraw, _, ImageFont = _pil()
    img = Image.new('RGB', (w, h), (255, 64, face_code))
    d = ImageDraw.Draw(img)
    cell_w, cell_h = w / 4, h / 4
    for i in range(1, 4):
        d.line([(i * cell_w, 0), (i * cell_w, h)], fill=(255, 160, face_code), width=max(1, w // 120))
        d.line([(0, i * cell_h), (w, i * cell_h)], fill=(255, 160, face_code), width=max(1, h // 120))
    try:
        font = ImageFont.load_default(size=max(8, int(cell_h * 0.45)))
    except TypeError:
        font = ImageFont.load_default()
    for r in range(4):
        for c in range(4):
            d.text(((c + 0.3) * cell_w, (r + 0.25) * cell_h), str(r * 4 + c + 1), fill=(255, 255, face_code), font=font)
    f = max(4, w // 10)
    for (x, y), g in zip(((0, 0), (w - f, 0), (0, h - f), (w - f, h - f)), (255, 200, 128, 0)):
        d.rectangle([x, y, x + f - 1, y + f - 1], fill=(255, g, face_code))
    if label:
        d.text((w * 0.05, h * 0.42), label, fill=(255, 230, face_code), font=font)
    return img


def _homography(src, dst):
    """Coefficients (a..h) mapping dst (output) points to src (texture) points, for Image.PERSPECTIVE."""
    a, b = [], []
    for (u, v), (x, y) in zip(src, dst):
        a.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); b.append(u)
        a.append([0, 0, 0, x, y, 1, -v * x, -v * y]); b.append(v)
    return solve(a, b)


class Renderer:
    """Renders tile regions (logical px) at `ss` supersampling.

    mode 'art' warps the marker art (`marker_face`); mode 'flat' fills the
    same quad with each face's base colour. The two are measurement-
    equivalent by construction (R is 255 and B is the face code everywhere
    on a face; only G differs), which tests/test_track.py checks; 'flat' is
    about five times faster and is what gate 1 uses.
    """

    def __init__(self, ss: int = 8, tile=TILE, region=REGION, mode: str = 'flat'):
        Image, *_ = _pil()
        if mode not in ('flat', 'art'):
            raise ToolError('usage', "Renderer mode must be 'flat' or 'art'.")
        self.ss, self.tile, self.region, self.mode = ss, tile, region, mode
        tw, th = int(round(tile[2] * ss)), int(round(tile[3] * ss))
        if mode == 'art':
            self.front = marker_face(tw, th, FRONT, 'FRONT')
            self.back = marker_face(tw, th, BACK, 'BACK')
            strip = Image.new('RGB', (tw, 2 * th))
            strip.paste(self.front, (0, 0))
            strip.paste(self.back, (0, th))
            self.strip = strip
        self._cache = {}

    def flip(self, theta: float, d: float, axis: float = 0.5):
        key = ('flip', round(theta, 9), d, axis)
        if key in self._cache:
            return self._cache[key]
        Image, *_ = _pil()
        ss, (tx, ty, tw, th), (rx, ry, rw, rh) = self.ss, self.tile, self.region
        out = Image.new('RGB', (rw * ss, rh * ss))
        (ta, tb), (ba, bb) = track.flip_corners(theta, ty, th, tw, tx + tw / 2, axis, 1.0 / d)
        if abs(ta[1] - ba[1]) * ss > 1e-3:
            front = track.visible_face(theta) == 'front'
            dst = [((x - rx) * ss, (y - ry) * ss) for x, y in (ta, tb, bb, ba)]
            # Warp with an exact homography and NEAREST sampling (the quad's edges are decided by pixel-centre
            # inside tests, so they are unbiased; ImageDraw.polygon fills inclusively and adds ~1/ss px).
            if self.mode == 'flat':
                face = Image.new('RGB', (64, 64), (255, 64, FRONT if front else BACK))
            else:
                face = self.front if front else self.back
            W, H = face.size
            # Material top edge = texture top for the front; the back's art is upright at 180 degrees.
            src = [(0, 0), (W, 0), (W, H), (0, H)] if front else [(0, H), (W, H), (W, 0), (0, 0)]
            x0 = max(0, int(math.floor(min(x for x, _ in dst))) - 1)
            y0 = max(0, int(math.floor(min(y for _, y in dst))) - 1)
            x1 = min(out.width, int(math.ceil(max(x for x, _ in dst))) + 1)
            y1 = min(out.height, int(math.ceil(max(y for _, y in dst))) + 1)
            local = [(x - x0, y - y0) for x, y in dst]
            warped = face.transform((x1 - x0, y1 - y0), Image.PERSPECTIVE, _homography(src, local), Image.NEAREST,
                                    fillcolor=(0, 0, 0))
            out.paste(warped, (x0, y0))
        img = out.reduce(ss)
        self._cache[key] = img
        return img

    def slide(self, front_height: float):
        key = ('slide', round(front_height, 9))
        if key in self._cache:
            return self._cache[key]
        Image, *_ = _pil()
        ss, (tx, ty, tw, th), (rx, ry, rw, rh) = self.ss, self.tile, self.region
        out = Image.new('RGB', (rw * ss, rh * ss))
        offset = (th - front_height) * ss          # strip rows scrolled out of the top
        tile_box = (int(round((tx - rx) * ss)), int(round((ty - ry) * ss)))
        if self.mode == 'flat':
            from PIL import ImageDraw
            draw = ImageDraw.Draw(out)
            x0, y0 = tile_box
            x1, y1 = x0 + int(round(tw * ss)), y0 + int(round(th * ss))
            seam = y0 + front_height * ss
            draw.rectangle([x0, y0, x1 - 1, y1 - 1], fill=(255, 64, BACK))
            full = int(math.floor(seam))
            if full > y0:
                draw.rectangle([x0, y0, x1 - 1, full - 1], fill=(255, 64, FRONT))
            frac = seam - full
            if frac > 0 and full < y1:   # partial row: exact area mix of the two faces
                draw.rectangle([x0, full, x1 - 1, full], fill=(255, 64, int(round(BACK * (1 - frac) + FRONT * frac))))
        else:
            TW, TH = self.strip.size
            view = self.strip.transform((TW, TH // 2), Image.AFFINE, (1, 0, 0, 0, 1, offset), Image.BILINEAR,
                                        fillcolor=(255, 64, BACK))
            out.paste(view, tile_box)
        img = out.reduce(ss)
        self._cache[key] = img
        return img


def degrade(region_img, profile: dict, rgb565: bool = True):
    """Device framebuffer (RGB565) then capture path (box downscale, Gaussian blur), 8-bit output."""
    Image, _, ImageFilter, _ = _pil()
    img = region_img
    if rgb565:
        lut5 = [((round(v * 31 / 255) << 3) | (round(v * 31 / 255) >> 2)) for v in range(256)]
        lut6 = [((round(v * 63 / 255) << 2) | (round(v * 63 / 255) >> 4)) for v in range(256)]
        img = img.point(lut5 + lut6 + lut5)
    s = profile['scale']
    if s != 1.0:
        if profile.get('scaler', 'area') == 'area':
            # Exact area resampling for a rational scale up/down: replicate, then box-average whole blocks.
            from fractions import Fraction
            q = Fraction(s).limit_denominator(16)
            if abs(float(q) - s) > 1e-9:
                raise ToolError('usage', f'Area scaler needs a rational scale with denominator <= 16, got {s}.')
            img = img.resize((img.width * q.numerator, img.height * q.numerator), Image.NEAREST).reduce(q.denominator)
        else:
            img = img.resize((int(round(img.width * s)), int(round(img.height * s))), Image.BOX)
    if profile['blur']:
        img = img.filter(ImageFilter.GaussianBlur(profile['blur']))
    return img


def _family_value(kind, truth, tau):
    fam = track.family(truth['family'])
    p = fam(tau / truth['duration_ms'], truth['params'])
    return truth['start'] + (truth['end'] - truth['start']) * p if kind == 'flip' else p


def capture_plan(prof: dict, rnd: random.Random, T: float, repeats: int, clock: str = 'vsync'):
    """Per repeat: (id, t0 host, phase, [(capture time, local time shown, reported timestamp)]). See module docstring."""
    out = []
    for k in range(repeats):
        rid = f'r{k + 1:02d}'
        t0 = 10000.0 * (k + 1) + rnd.uniform(-500, 500)
        phase = rnd.uniform(0.0, P)
        c = t0 - 140.0 + rnd.uniform(0.0, prof['interval_ms'])
        times = []
        while c < t0 + T + 180.0:
            times.append(c)
            c += prof['interval_ms'] * (1.0 + rnd.uniform(-prof['jitter'], prof['jitter']))
        samples = []
        for c in times:
            if clock == 'vsync':
                tau = phase + math.floor((c - prof['latency_ms'] - t0 - phase) / P) * P
            else:
                tau = c - prof['latency_ms'] - t0
            samples.append((c, tau, c + rnd.gauss(0.0, prof['timestamp_sigma_ms'])))
        out.append((rid, t0, phase, samples))
    return out


def model_capture(kind: str, profile_name: str, seed: int, *, repeats: int = 5, clock: str = 'vsync',
                  noise_px: float = 0.05, truth: dict | None = None, timestamp_sigma_ms: float | None = None):
    """Observations straight from the forward model (no images) plus Gaussian pixel noise: fitter-only tests.

    Returns (observations, truth, spec_dict) like `synth_capture`, in logical px (scale 1, top 0).
    """
    prof = dict(PROFILES[profile_name])
    if timestamp_sigma_ms is not None:
        prof['timestamp_sigma_ms'] = timestamp_sigma_ms
    truth = dict(TRUTH[kind], **(truth or {}))
    rnd = random.Random(f'model/{kind}/{profile_name}/{seed}')
    T = truth['duration_ms']
    _, ty, tw, th = TILE
    obs, reps = [], []
    for rid, t0, phase, samples in capture_plan(prof, rnd, T, repeats, clock):
        for i, (c, tau, ts) in enumerate(samples):
            v = _family_value(kind, truth, tau)
            o = track.Observation(t_ms=ts, repeat=rid, index=i)
            if kind == 'flip':
                u, lo, wu, wl = track.flip_edges(v, 0.0, th, tw, truth.get('axis', 0.5), 1.0 / truth['d'])
                o.height = lo - u + rnd.gauss(0, noise_px)
                if o.height >= 0.5:
                    o.upper, o.lower = u + rnd.gauss(0, noise_px), lo + rnd.gauss(0, noise_px)
                    o.w_upper, o.w_lower = wu + rnd.gauss(0, noise_px), wl + rnd.gauss(0, noise_px)
                o.face = track.visible_face(v)
            else:
                o.height = th + rnd.gauss(0, noise_px)
                o.front = th * (1.0 - v) + rnd.gauss(0, noise_px)
            obs.append(o)
        reps.append({'id': rid, 't0_ms': t0, 't0_capture_ms': t0 + prof['latency_ms'], 'phase_ms': phase})
    truth_out = dict(truth, kind=kind, profile=profile_name, seed=seed, clock=clock, repeats=reps, scale=1.0,
                     frame_period_ms=P)
    if kind == 'flip':
        truth_out['geometry_capture_px'] = {'top': 0.0, 'height': th, 'width': tw}
        truth_out['d_capture_px'] = truth['d']
    else:
        truth_out['geometry_capture_px'] = {'tile_height': th}
    spec = {'kind': kind, 'region': [0, 0, 1, 1], 'clock': 'vsync', 'timestamp_sigma_ms': prof['timestamp_sigma_ms']}
    if kind == 'flip':
        spec.update(start_deg=truth['start'], end_deg=truth['end'])
    return obs, truth_out, spec


def synth_capture(kind: str, profile_name: str, seed: int, *, repeats: int = 5, ss: int = 8, clock: str = 'vsync',
                  truth: dict | None = None, renderer: Renderer | None = None, full_frame: bool = False):
    """Synthetic capture of `repeats` runs of one motion. Returns (frames, truth, spec_dict).

    frames: list of track.Frame (images are region-sized unless full_frame,
    in which case they are whole 480x800 frames scaled by the profile).
    """
    if kind not in track.KINDS:
        raise ToolError('usage', f'kind must be one of {list(track.KINDS)}')
    if profile_name not in PROFILES:
        raise ToolError('usage', f'Unknown profile {profile_name!r}.', known=sorted(PROFILES))
    Image, *_ = _pil()
    prof = PROFILES[profile_name]
    truth = dict(TRUTH[kind], **(truth or {}))
    rnd = random.Random(f'{kind}/{profile_name}/{seed}')
    rend = renderer or Renderer(ss)
    T = truth['duration_ms']
    s = prof['scale']
    rx, ry, rw, rh = REGION
    frames, reps = [], []
    for rid, t0, phase, samples in capture_plan(prof, rnd, T, repeats, clock):
        for c, tau, ts in samples:
            v = _family_value(kind, truth, tau)
            if kind == 'flip':
                img = rend.flip(v, truth['d'], truth.get('axis', 0.5))
            else:
                img = rend.slide(TILE[3] * (1.0 - v))
            img = degrade(img, prof)
            if full_frame:
                frame = Image.new('RGB', (int(round(FRAME[0] * s)), int(round(FRAME[1] * s))))
                frame.paste(img, (int(round(rx * s)), int(round(ry * s))))
                img = frame
            frames.append(track.Frame(t_ms=ts, repeat=rid, image=img))
        reps.append({'id': rid, 't0_ms': t0, 't0_capture_ms': t0 + prof['latency_ms'], 'phase_ms': phase})
    region = [rx * s, ry * s, rw * s, rh * s] if full_frame else [0, 0, rw * s, rh * s]
    origin = (0.0, 0.0) if full_frame else (rx * s, ry * s)
    truth_out = dict(truth, kind=kind, profile=profile_name, seed=seed, clock=clock, repeats=reps,
                     scale=s, region_origin=list(origin), frame_period_ms=P, profile_params=prof, ss=ss)
    if kind == 'flip':
        truth_out['geometry_capture_px'] = {'top': (TILE[1] * s) - origin[1], 'height': TILE[3] * s,
                                            'width': TILE[2] * s}
        truth_out['d_capture_px'] = truth['d'] * s
    else:
        truth_out['geometry_capture_px'] = {'tile_height': TILE[3] * s}
    spec = {'kind': kind, 'region': region, 'clock': 'vsync', 'px_per_logical': s,
            'timestamp_sigma_ms': prof['timestamp_sigma_ms'],
            't0_kind': 'injection' if profile_name == 'emulator' else 'pixel_onset'}
    if kind == 'flip':
        spec.update(start_deg=truth['start'], end_deg=truth['end'])
    return frames, truth_out, spec


def write_capture(out_dir: Path, frames, truth, spec) -> dict:
    """Write frames (PNG), frames.json, spec.json and truth.json: the `track fit` input layout."""
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest = []
    counters = {}
    for f in frames:
        i = counters.get(f.repeat, 0)
        counters[f.repeat] = i + 1
        rel = f'{f.repeat}/{i:04d}.png'
        (out_dir / f.repeat).mkdir(exist_ok=True)
        f.image.save(out_dir / rel)
        manifest.append({'file': rel, 't_ms': round(f.t_ms, 4), 'repeat': f.repeat})
    (out_dir / 'frames.json').write_text(json.dumps({'frames': manifest}, indent=1), encoding='utf-8')
    (out_dir / 'spec.json').write_text(json.dumps(spec, indent=2), encoding='utf-8')
    (out_dir / 'truth.json').write_text(json.dumps(truth, indent=2), encoding='utf-8')
    return {'dir': str(out_dir.resolve()), 'frames': len(manifest)}


# --------------------------------------------------------------------------------------------- gate 1

def trajectory_error(kind: str, fit: track.FamilyFit, truth: dict, spec: track.TrackSpec, step_ms: float = 1.0):
    """Max |edge(fitted curve, fitted geometry) - edge(true curve, true geometry)| over local time, capture px.

    Fitted local time 0 is aligned with true local time 0 by the best shift
    within +-300 ms (a pure time offset is the t0 estimate's job, scored
    separately as t0_error_ms).
    """
    T = truth['duration_ms']
    g = truth['geometry_capture_px']

    def true_edges(tau):
        v = _family_value(kind, truth, tau)
        if kind == 'flip':
            return track.flip_edges(v, g['top'], g['height'], g['width'], truth.get('axis', 0.5),
                                    1.0 / truth['d_capture_px'])
        return (g['tile_height'] * (1.0 - v),)

    sh = fit.shared

    def fit_edges(tau):
        v = track._value_at(fit, tau, spec)
        if kind == 'flip':
            return track.flip_edges(v, sh['top'], sh['height'], sh['width'], sh.get('axis', spec.axis), sh['k'])
        return (track.slide_front(v, sh['f_start'], sh['f_end'], sh['tile_height']),)

    taus = [i * step_ms for i in range(-20, int((T + 60) / step_ms))]
    truth_e = [true_edges(t) for t in taus]

    def diff(a, b):
        if len(a) == 4:
            # Widths as an unordered pair: at 90 degrees the edges coincide and the screen-order labels swap,
            # so a sub-millisecond timing difference would otherwise read as a full width difference.
            return max(abs(a[0] - b[0]), abs(a[1] - b[1]),
                       min(max(abs(a[2] - b[2]), abs(a[3] - b[3])), max(abs(a[2] - b[3]), abs(a[3] - b[2]))))
        return abs(a[0] - b[0])

    def worst(shift):
        return max(diff(fit_edges(t - shift), te) for t, te in zip(taus, truth_e))

    best = min(((worst(sft), sft) for sft in [x * 5.0 for x in range(-60, 61)]), key=lambda v: v[0])
    lo = best[1]
    for d in (2.0, 1.0, 0.5, 0.25, 0.1, 0.05):
        best = min(((worst(lo + j * d), lo + j * d) for j in (-2, -1, 0, 1, 2)), key=lambda v: v[0])
        lo = best[1]
    return best[0], best[1]


def _truth_fit(kind, truth):
    fam = track.family(truth['family'])
    shared = {'T': truth['duration_ms'], **dict(zip(fam.params, truth['params']))}
    return track.FamilyFit(fam, 'continuous', shared, {}, {}, {}, 0, 1, 1, {}, {}, True, {})


def gate1_case(kind: str, profile: str, seed: int, *, ss: int = 8, families=GATE_FAMILIES, repeats: int = 5,
               renderer: Renderer | None = None, frames=None, truth=None, spec_dict=None) -> dict:
    """One gate-1 case: synthesise, extract, fit; compare with truth."""
    if frames is None:
        frames, truth, spec_dict = synth_capture(kind, profile, seed, repeats=repeats, ss=ss, renderer=renderer)
    spec = track.TrackSpec.from_json(dict(spec_dict, families=list(families)))
    obs, info = track.observe(frames, spec)
    report = track.fit_track(obs, spec, info=info)
    fit = report['_fit']
    traj, shift = trajectory_error(kind, fit, truth, spec)
    tfit = _truth_fit(kind, truth)
    t50_true, t90_true = track.progress_time(tfit, 0.5), track.progress_time(tfit, 0.9)
    t0_err = []
    for e in report['repeats']:
        tr = next(r for r in truth['repeats'] if r['id'] == e['id'])
        if e.get('t0_ms') is not None:
            t0_err.append(e['t0_ms'] - tr['t0_capture_ms'])
    out = {
        'kind': kind, 'profile': profile, 'seed': seed,
        'fps': report['capture']['fps'],
        'family_true': truth['family'], 'family_fit': fit.family.name,
        'family_recovered': fit.family.name == truth['family'],
        'duration_true_ms': truth['duration_ms'], 'duration_fit_ms': round(fit.shared['T'], 3),
        'duration_error_ms': round(fit.shared['T'] - truth['duration_ms'], 3),
        'duration_uncertainty_ms': report['best']['duration_uncertainty_ms'],
        't50_error_ms': round(track.progress_time(fit, 0.5) - t50_true, 3),
        't90_error_ms': round(track.progress_time(fit, 0.9) - t90_true, 3),
        'span_10_90_error_ms': round((track.progress_time(fit, 0.9) - track.progress_time(fit, 0.1))
                                     - (t90_true - track.progress_time(tfit, 0.1)), 3),
        'clock_check': report['clock_check'],
        'trajectory_max_px': round(traj, 4), 'trajectory_shift_ms': round(shift, 3),
        'rms_px': report['best']['rms_px'], 'max_px': report['best']['max_px'],
        'holdout': report['holdout'],
        't0_error_ms': [round(v, 3) for v in t0_err],
        'acceptance_passed': report['acceptance']['passed'], 'acceptance_reasons': report['acceptance']['reasons'],
    }
    if kind == 'flip':
        out['d_true_px'] = truth['d_capture_px']
        out['d_fit_px'] = report['best']['perspective']['d_px']
        out['easing_fit'] = report['best']['easing']
    else:
        out['easing_fit'] = report['best']['easing']
    out['_report'] = report
    return out


# Gate-1 thresholds per capture profile. Both T and the 10-90% progress span are gated: T and times measured
# from the fitted start can slide along the T/shape/t0 valley of flat-tailed easings when edges carry
# systematic error (lumia-box: T +20 ms, span < 1 ms), so the span is the robust number. Thresholds are set from the measured worst case over seeds 1-10
# plus margin. Profiles without an entry (lumia-box) are reported, not gated on time.
GATE1 = {
    'rms_px': 1.0,
    'trajectory_max_px': 1.0,
    'span_10_90_ms': {'lumia': 5.0, 'emulator': 10.0},
    'duration_ms': {'lumia': 5.0, 'emulator': 10.0},
}


def gate1(seeds, kinds=track.KINDS, profiles=('emulator', 'lumia'), ss: int = 8, families=GATE_FAMILIES) -> dict:
    """Run gate 1 over seeds in this process; returns cases, a median/worst table and pass/fail against GATE1."""
    renderer = Renderer(ss)
    cases = []
    for kind in kinds:
        for profile in profiles:
            for seed in seeds:
                c = gate1_case(kind, profile, seed, ss=ss, families=families, renderer=renderer)
                c.pop('_report')
                cases.append(c)
    return summarise_gate1(cases, kinds, profiles)


def summarise_gate1(cases, kinds, profiles) -> dict:
    table = []
    failures = []
    for kind in kinds:
        for profile in profiles:
            cs = [c for c in cases if c['kind'] == kind and c['profile'] == profile]
            if not cs:
                continue

            def stat(key, cs=cs):
                vals = [c[key] for c in cs]
                return {'mean': round(statistics.fmean(vals), 3), 'median_abs': round(statistics.median(abs(v) for v in vals), 3),
                        'worst_abs': round(max(abs(v) for v in vals), 3)}
            row = {'kind': kind, 'profile': profile, 'seeds': len(cs),
                   'fps': round(statistics.median(c['fps'] for c in cs), 1),
                   'duration_error_ms': stat('duration_error_ms'), 't50_error_ms': stat('t50_error_ms'),
                   't90_error_ms': stat('t90_error_ms'), 'span_10_90_error_ms': stat('span_10_90_error_ms'),
                   'trajectory_max_px': stat('trajectory_max_px'),
                   'rms_px': stat('rms_px'), 'max_px': stat('max_px'),
                   't0_error_ms': {'mean': round(statistics.fmean(v for c in cs for v in c['t0_error_ms']), 3),
                                   'worst_abs': round(max(abs(v) for c in cs for v in c['t0_error_ms']), 3)},
                   'family_recovered': sum(c['family_recovered'] for c in cs)}
            table.append(row)
            gated = profile in GATE1['span_10_90_ms']
            for c in cs:
                why = []
                if c['rms_px'] > GATE1['rms_px']:
                    why.append(f"rms {c['rms_px']} px")
                if c['trajectory_max_px'] > GATE1['trajectory_max_px']:
                    why.append(f"trajectory {c['trajectory_max_px']} px")
                if gated and abs(c['span_10_90_error_ms']) > GATE1['span_10_90_ms'][profile]:
                    why.append(f"10-90% span error {c['span_10_90_error_ms']} ms")
                if gated and abs(c['duration_error_ms']) > GATE1['duration_ms'][profile]:
                    why.append(f"duration error {c['duration_error_ms']} ms")
                if not c['acceptance_passed']:
                    why.append('fit acceptance: ' + '; '.join(c['acceptance_reasons']))
                if why:
                    failures.append({'kind': kind, 'profile': profile, 'seed': c['seed'], 'why': why})
    return {'passed': not failures, 'thresholds': GATE1, 'table': table, 'failures': failures, 'cases': cases}
