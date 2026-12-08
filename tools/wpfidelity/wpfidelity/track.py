"""`wpfidelity track` core (#128): fit a parametric motion model to tracked edge positions.

Shell motion (live tile flips and cycles) runs inside the Windows Phone shell,
so it can only be measured from screen captures at about 20 fps (emulator) or
47 fps (Lumia over USB), with irregular intervals and host timestamps. Reading
an angle per frame is useless near 0 and 90 degrees (the projected height goes
as cos theta), so nothing here estimates a per-frame angle. Instead one shared
curve is fitted, across K repeats, directly to the pixel positions of the
tile's edges, and acceptance is a pixel residual.

Pipeline (`fit_track`):
1. **Features** (`extract_flip`, `extract_slide`): per frame, from a region of
   interest, the visible face's upper and lower screen edges (sub-pixel), the
   face widths along those edges, and which face is showing; for a slide, the
   visible height of the front content. All are area integrals of a coverage
   channel, so they are exact under box downscaling and symmetric blur and
   insensitive to RGB565 quantisation (see "Marker art").
2. **Forward model** (`flip_edges`, `slide_front`): angle or progress to edges.
3. **Motion model**: value(t) = start + (end - start) * E((t - t0_k) / T), with
   E from `Family` (linear, the Silverlight easings in `wpfidelity.easing`,
   CSS-style cubic-bezier).
4. **Fit** (`track_fit.least_squares`, stdlib Levenberg-Marquardt): shared T,
   easing parameters, perspective and geometry; per-repeat clock parameter.
   Pixel residuals only. Families are ranked by BIC.
5. **Evidence rules** (plan section "Evidence rules"): repeats with a capture
   gap over 1.5x the median interval inside the motion window are rejected;
   r03 is held out and confirmed with the shape frozen; the capture interval
   distribution is reported and timing is only qualified at >= 40 fps.

Marker art (see `track_synth.marker_face`): every marker colour has R = 255,
so R is a coverage channel against the black Start background (any mixture of
marker colours keeps R = 255; an anti-aliased, downscaled or blurred edge
against black gives R = 255 * coverage). B encodes the face: 0 on the front
face, 255 on the back. G is free for content (grid, digits, fiducials). 0 and
255 are exact in RGB565. A white (light-theme) background breaks this; give
`levels` in the spec for another background.

Projection (`flip_edges`), with assumptions marked:
- The face rotates about a horizontal axis at `axis` (fraction of the tile
  height, default 0.5: PlaneProjection's default CenterOfRotationY).
- Perspective division with camera distance d (fitted as k = 1/d, k = 0 is
  orthographic), centre of projection on the axis line at the tile's
  horizontal centre. ASSUMPTION: Silverlight's PlaneProjection projects about
  the element centre with a framework-fixed camera distance that is not a
  public property; we do not assert its value. d is fitted and gate 2 decides.
- Sign convention (ours): positive theta tips the material top edge away from
  the viewer. Silverlight's RotationX sign is not asserted; give start/end in
  the spec and compare the fit for both signs if unsure.
- Front face visible while cos(theta) > 0, back face otherwise. The back
  face's art is upright at 180 degrees (its top row on the material bottom
  edge), not mirrored.

Clock models (spec `clock`):
- `continuous`: the frame at host timestamp t shows local time t - t0_k.
  Observed in tests: on vsync-quantised captures with 1.5 ms timestamp
  jitter this model left up to 2.6 px residuals, flagged the fastest
  frames as outliers and returned T 16 ms long on a 420 ms flip; prefer
  `vsync` unless gate 2 shows the clock is continuous.
- In `vsync` mode timestamps only choose ticks, so the fitted time scale is
  the assumed period: a 1% period error is a 1% duration error with no
  pixel signature. `clock_check` regresses host time on the assigned tick
  index (motion frames, pooled within repeats) and fails acceptance when
  the implied period disagrees with `frame_period_ms`.
- `vsync` (default): the shell renders on ticks of period P (16.67 ms), so the
  content captured at t shows local time phase_k + n_i * P for some integer
  n_i, up to one frame older than t. The fitter assigns n_i (non-decreasing,
  within one tick of the nominal time, chosen by pixel residual with a
  Viterbi pass) and fits phase_k. Host timestamp noise then only has to be
  smaller than half a tick. ASSUMPTION: whether the shell's animation clock is
  tick-quantised is unverified; gate 2 decides, and `continuous` is kept.
"""
from __future__ import annotations

import itertools
import math
import statistics
from dataclasses import dataclass, field

from . import easing as sl_easing
from .errors import ToolError
from .track_fit import least_squares

FRAME_PERIOD_MS = 1000.0 / 60.0
KINDS = ('flip', 'slide')
CLOCKS = ('vsync', 'continuous')

# --------------------------------------------------------------------------------------------- easing families

_SL_KINDS = ('ExponentialEase', 'PowerEase', 'QuadraticEase', 'CubicEase', 'QuarticEase', 'QuinticEase', 'SineEase',
             'CircleEase', 'BackEase', 'ElasticEase', 'BounceEase')
# Free parameters per Silverlight easing: (name, lower, upper, starts). Others use easing.DEFAULTS, fixed.
_SL_PARAMS = {
    'ExponentialEase': [('Exponent', 0.01, 30.0, (2.0, 6.0, 12.0))],
    'PowerEase': [('Power', 0.2, 12.0, (2.0, 3.5, 6.0))],
    'BackEase': [('Amplitude', 0.0, 3.0, (0.3, 1.0))],
}
_BEZIER_STARTS = ((0.25, 0.1, 0.25, 1.0), (0.42, 0.0, 1.0, 1.0), (0.0, 0.0, 0.58, 1.0), (0.42, 0.0, 0.58, 1.0))

DEFAULT_FAMILIES = ('linear', 'SineEase/EaseInOut', 'QuadraticEase/EaseInOut', 'CubicEase/EaseInOut',
                    'ExponentialEase/EaseIn', 'ExponentialEase/EaseOut', 'ExponentialEase/EaseInOut',
                    'PowerEase/EaseIn', 'PowerEase/EaseOut', 'PowerEase/EaseInOut', 'cubic-bezier')


def cubic_bezier(u: float, x1: float, y1: float, x2: float, y2: float) -> float:
    """CSS cubic-bezier(x1, y1, x2, y2) progress at time fraction u (x1, x2 in [0, 1])."""
    if u <= 0.0:
        return 0.0
    if u >= 1.0:
        return 1.0

    def bx(s):
        return 3.0 * (1 - s) ** 2 * s * x1 + 3.0 * (1 - s) * s * s * x2 + s ** 3

    s = u
    for _ in range(8):
        err = bx(s) - u
        if abs(err) < 1e-12:
            break
        d = 3.0 * (1 - s) ** 2 * x1 + 6.0 * (1 - s) * s * (x2 - x1) + 3.0 * s * s * (1 - x2)
        if abs(d) < 1e-9:
            break
        s = min(1.0, max(0.0, s - err / d))
    if abs(bx(s) - u) > 1e-10:
        lo, hi = 0.0, 1.0
        for _ in range(60):
            s = (lo + hi) * 0.5
            if bx(s) < u:
                lo = s
            else:
                hi = s
    return 3.0 * (1 - s) ** 2 * s * y1 + 3.0 * (1 - s) * s * s * y2 + s ** 3


def _sl_ease_in(kind: str):
    """Fast ease-in core for one Silverlight easing (mirrors easing._ease_in; checked against it in the tests)."""
    if kind == 'ExponentialEase':
        def f(t, p):
            a = p[0]
            return t if abs(a) < 2.2204460492503131e-15 else (math.exp(a * t) - 1.0) / (math.exp(a) - 1.0)
        return f
    if kind == 'PowerEase':
        return lambda t, p: math.pow(t, max(0.0, p[0])) if t > 0 else 0.0
    if kind == 'QuadraticEase':
        return lambda t, p: t * t
    if kind == 'CubicEase':
        return lambda t, p: t * t * t
    if kind == 'QuarticEase':
        return lambda t, p: t * t * t * t
    if kind == 'QuinticEase':
        return lambda t, p: t * t * t * t * t
    if kind == 'SineEase':
        return lambda t, p: 1.0 - math.sin(math.pi * 0.5 * (1.0 - t))
    if kind == 'BackEase':
        return lambda t, p: t * t * t - t * max(0.0, p[0]) * math.sin(math.pi * t)
    defaults = dict(sl_easing.DEFAULTS.get(kind, {}))
    return lambda t, p: sl_easing._ease_in(kind, t, defaults)


def _make_fn(name: str, kind: str, mode: str):
    if name == 'linear':
        return lambda u, p: u
    if name == 'cubic-bezier':
        return lambda u, p: cubic_bezier(u, *p)
    g = _sl_ease_in(kind)
    if mode == 'EaseIn':
        return g
    if mode == 'EaseOut':
        return lambda u, p: 1.0 - g(1.0 - u, p)
    return lambda u, p: g(u * 2.0, p) * 0.5 if u < 0.5 else (1.0 - g((1.0 - u) * 2.0, p)) * 0.5 + 0.5


@dataclass(frozen=True)
class Family:
    """One easing family: a name, its free parameters, bounds and multi-start values."""
    name: str
    params: tuple = ()
    lower: tuple = ()
    upper: tuple = ()
    starts: tuple = ((),)

    @property
    def kind(self):
        return self.name.split('/')[0]

    @property
    def mode(self):
        return self.name.split('/')[1] if '/' in self.name else 'EaseOut'

    def __post_init__(self):
        object.__setattr__(self, '_fn', _make_fn(self.name, self.kind, self.mode))

    def __call__(self, u: float, p) -> float:
        return self._fn(0.0 if u < 0.0 else 1.0 if u > 1.0 else u, p)

    def describe(self, p) -> dict | None:
        """The easing as a spec.json-style object (easing.from_spec accepts the Silverlight ones)."""
        if self.name == 'linear':
            return None
        if self.name == 'cubic-bezier':
            return {'type': 'cubic-bezier', **dict(zip(('x1', 'y1', 'x2', 'y2'), (float(v) for v in p)))}
        out = {'type': self.kind, 'mode': self.mode}
        out.update(sl_easing.DEFAULTS.get(self.kind, {}))
        out.update({k: float(v) for k, v in zip(self.params, p)})
        return out


def family(name: str) -> Family:
    if name == 'linear':
        return Family('linear')
    if name == 'cubic-bezier':
        return Family('cubic-bezier', ('x1', 'y1', 'x2', 'y2'), (0.0, -1.0, 0.0, -1.0), (1.0, 2.0, 1.0, 2.0),
                      _BEZIER_STARTS)
    kind, _, mode = name.partition('/')
    mode = mode or 'EaseOut'
    if kind not in _SL_KINDS or mode not in sl_easing.MODES:
        raise ToolError('usage', f'Unknown easing family {name!r}.',
                        known=['linear', 'cubic-bezier'] + [f'{k}/{m}' for k in _SL_KINDS for m in sl_easing.MODES])
    spec = _SL_PARAMS.get(kind, [])
    names = tuple(s[0] for s in spec)
    starts = tuple(itertools.product(*[s[3] for s in spec])) if spec else ((),)
    return Family(f'{kind}/{mode}', names, tuple(s[1] for s in spec), tuple(s[2] for s in spec), starts)


# --------------------------------------------------------------------------------------------- forward models

def flip_edges(theta_deg: float, top: float, height: float, width: float, axis: float = 0.5, k: float = 0.0):
    """Projected (upper_y, lower_y, upper_width, lower_width) of a face rotated by theta about a horizontal axis.

    `top`, `height`, `width` are the face at rest (theta 0); `axis` is the
    rotation axis as a fraction of the height; k = 1/d is the inverse camera
    distance. Screen order (upper, lower) is returned, so nothing relabels at
    90 degrees. See the module docstring for the conventions.
    """
    th = math.radians(theta_deg)
    c, s = math.cos(th), math.sin(th)
    ya = top + axis * height
    ra, rb = -axis * height, (1.0 - axis) * height
    sa = 1.0 / (1.0 - k * ra * s)
    sb = 1.0 / (1.0 - k * rb * s)
    ya_, yb_ = ya + ra * c * sa, ya + rb * c * sb
    if ya_ <= yb_:
        return ya_, yb_, width * sa, width * sb
    return yb_, ya_, width * sb, width * sa


def flip_corners(theta_deg: float, top: float, height: float, width: float, cx: float, axis: float = 0.5,
                 k: float = 0.0):
    """The four projected corners of the material edges: ((xl, y), (xr, y)) for the material top, then bottom."""
    th = math.radians(theta_deg)
    c, s = math.cos(th), math.sin(th)
    ya = top + axis * height
    out = []
    for r in (-axis * height, (1.0 - axis) * height):
        sc = 1.0 / (1.0 - k * r * s)
        y = ya + r * c * sc
        out.append(((cx - width / 2 * sc, y), (cx + width / 2 * sc, y)))
    return out


def visible_face(theta_deg: float) -> str:
    return 'front' if math.cos(math.radians(theta_deg)) > 0 else 'back'


def slide_front(progress: float, f_start: float, f_end: float, tile_height: float) -> float:
    """Visible height of the front content of a vertical slide (cycle) at a progress, clipped to the tile."""
    v = f_start + (f_end - f_start) * progress
    return min(max(v, 0.0), tile_height)


# --------------------------------------------------------------------------------------------- features

@dataclass
class Observation:
    """Features of one captured frame. Lengths in capture pixels, times in host ms."""
    t_ms: float
    repeat: str
    index: int
    file: str | None = None
    height: float = 0.0           # flip: projected face height (band); slide: tile height
    upper: float | None = None    # flip: upper screen edge y (None when thinner than min_height)
    lower: float | None = None
    w_upper: float | None = None  # flip: face width along the upper/lower edge (None when unmeasurable)
    w_lower: float | None = None
    front: float | None = None    # slide: visible height of the front content
    face: str | None = None       # 'front', 'back' or None
    problem: str | None = None    # why the frame could not be read

    def to_json(self) -> dict:
        return {k: (round(v, 4) if isinstance(v, float) else v) for k, v in self.__dict__.items() if v is not None}


@dataclass
class Levels:
    """Channel levels: background and full-coverage values for R (coverage) and B (face code)."""
    bg_r: float = 0.0
    face_r: float = 255.0
    bg_b: float = 0.0
    face_b: float = 255.0


def _require_pillow():
    try:
        from PIL import Image  # noqa: F401
    except ImportError as exc:
        raise ToolError('environment', 'Pillow is required for `track` frame extraction and synthesis: '
                                       'pip install Pillow (the wpfidelity[pixels] extra).') from exc


def _planes(img, region):
    """(w, h, R bytes, B bytes) of the region (x, y, w, h), clipped to the image."""
    x, y, w, h = (int(round(v)) for v in region)
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(img.width, x + w), min(img.height, y + h)
    if x1 - x0 < 4 or y1 - y0 < 4:
        raise ToolError('config_invalid', f'Region {list(region)} is outside the {img.width}x{img.height} frame.')
    crop = img.convert('RGB').crop((x0, y0, x1, y1))
    r, _, b = crop.split()
    return x0, y0, x1 - x0, y1 - y0, r.tobytes(), b.tobytes()


def rest_extent(img, region, levels: Levels = Levels()) -> dict:
    """Bounds of the (rectangular, resting) face in the region, from coverage integrals: left, right, top, bottom."""
    x0, y0, w, h, rb, _ = _planes(img, region)
    span = levels.face_r - levels.bg_r
    cols = [(sum(rb[c::w]) - h * levels.bg_r) / span for c in range(w)]
    rows = [(sum(rb[r * w:(r + 1) * w]) - w * levels.bg_r) / span for r in range(h)]

    def extent(profile, origin):
        peak = sorted(profile)[int(len(profile) * 0.9)] or 1.0
        frac = [v / peak for v in profile]
        total = sum(frac)
        if total < 1.0:
            raise ToolError('config_invalid', 'No face found in the region of the first (rest) frame.')
        centre = sum((i + 0.5) * f for i, f in enumerate(frac)) / total
        return origin + centre - total / 2, origin + centre + total / 2

    left, right = extent(cols, x0)
    top, bottom = extent(rows, y0)
    return {'left': left, 'right': right, 'top': top, 'bottom': bottom}


def band_for(extent: dict, fraction: float = 0.5) -> tuple[int, int]:
    """Integer column range [b0, b1) of the central `fraction` of the face width (frame coordinates)."""
    cx = (extent['left'] + extent['right']) / 2
    half = (extent['right'] - extent['left']) * fraction / 2
    return int(math.ceil(cx - half)), int(math.floor(cx + half))


def extract_flip(img, region, band, levels: Levels = Levels(), min_height: float = 0.5, edge_margin: float = 2.0) -> dict:
    """Upper/lower edge y, edge widths and visible face of a flipping face. Frame coordinates, sub-pixel.

    The height is the band's coverage integral (exact under downscale and
    blur); the centre is the coverage centroid (error <= 0.125 px / height).
    Widths come from a line fitted to the row coverage integrals of rows at
    least `edge_margin` inside both edges, evaluated at the edges (the row
    integral of a trapezoid is exact; rows near the edges are avoided because
    blur mixes them). Below `min_height` only the height is returned.
    """
    x0, y0, w, h, rb, bb = _planes(img, region)
    b0, b1 = band[0] - x0, band[1] - x0
    if not (0 <= b0 < b1 <= w):
        raise ToolError('config_invalid', f'Column band {list(band)} is outside the region {list(region)}.')
    nb = b1 - b0
    span = levels.face_r - levels.bg_r
    a = [(sum(rb[r * w + b0:r * w + b1]) - nb * levels.bg_r) / (nb * span) for r in range(h)]
    height = sum(a)
    out = {'height': height, 'upper': None, 'lower': None, 'w_upper': None, 'w_lower': None, 'face': None}
    if height < min_height:
        return out
    centre = y0 + sum((r + 0.5) * v for r, v in enumerate(a)) / height
    upper, lower = centre - height / 2, centre + height / 2
    out.update(upper=upper, lower=lower)
    ys, ws = [], []
    for r in range(h):
        top_r, bot_r = y0 + r, y0 + r + 1
        if top_r >= upper + edge_margin and bot_r <= lower - edge_margin:
            ys.append(top_r + 0.5)
            ws.append((sum(rb[r * w:(r + 1) * w]) - w * levels.bg_r) / span)
    if len(ys) >= 3:
        my, mw = sum(ys) / len(ys), sum(ws) / len(ws)
        sxx = sum((y - my) ** 2 for y in ys)
        slope = sum((y - my) * (v - mw) for y, v in zip(ys, ws)) / sxx if sxx > 0 else 0.0
        out['w_upper'] = mw + slope * (upper - my)
        out['w_lower'] = mw + slope * (lower - my)
    rows = [r for r in range(h) if a[r] > 0.95] or [r for r in range(h) if a[r] > 0.5]
    if rows:
        sr = sum(sum(rb[r * w + b0:r * w + b1]) for r in rows) - len(rows) * nb * levels.bg_r
        sb = sum(sum(bb[r * w + b0:r * w + b1]) for r in rows) - len(rows) * nb * levels.bg_b
        if sr > 0:
            ratio = (sb / (levels.face_b - levels.bg_b)) / (sr / span)
            out['face'] = 'back' if ratio > 0.5 else 'front'
    return out


def extract_slide(img, region, band, levels: Levels = Levels()) -> dict:
    """Tile height and visible front-content height of a vertical slide (cycle), from band coverage integrals.

    Coverage alpha = (R - bg) / span and back fraction beta from B, so the
    front area per row is alpha - B-coverage; both are linear, hence exact
    under downscale and blur.
    """
    x0, y0, w, h, rb, bb = _planes(img, region)
    b0, b1 = band[0] - x0, band[1] - x0
    if not (0 <= b0 < b1 <= w):
        raise ToolError('config_invalid', f'Column band {list(band)} is outside the region {list(region)}.')
    nb = b1 - b0
    sr = sum(sum(rb[r * w + b0:r * w + b1]) for r in range(h))
    sb = sum(sum(bb[r * w + b0:r * w + b1]) for r in range(h))
    height = (sr - h * nb * levels.bg_r) / (nb * (levels.face_r - levels.bg_r))
    back = (sb - h * nb * levels.bg_b) / (nb * (levels.face_b - levels.bg_b))
    return {'height': height, 'front': height - back}


def estimate_levels(img, region, extent: dict, channel_b_from=None) -> Levels:
    """Levels from a rest frame: background from the region corners, face from the central block.

    `channel_b_from` optionally gives a second rest image (for example the
    slide's final frame, showing back content) for the B face level.
    """
    def block_mean(image, x, y, w, h):
        x0, y0, ww, hh, rb, bb = _planes(image, (x, y, w, h))
        n = ww * hh
        return sum(rb) / n, sum(bb) / n

    rx, ry, rw, rh = region
    corners = [block_mean(img, rx + dx, ry + dy, 4, 4) for dx in (0, rw - 4) for dy in (0, rh - 4)]
    bg_r = statistics.median(c[0] for c in corners)
    bg_b = statistics.median(c[1] for c in corners)
    cw = (extent['right'] - extent['left']) / 4
    ch = (extent['bottom'] - extent['top']) / 4
    cx, cy = (extent['left'] + extent['right']) / 2, (extent['top'] + extent['bottom']) / 2
    face_r, _ = block_mean(img, cx - cw, cy - ch, 2 * cw, 2 * ch)
    face_b = 255.0
    if channel_b_from is not None:
        _, face_b = block_mean(channel_b_from, cx - cw, cy - ch, 2 * cw, 2 * ch)
    return Levels(bg_r=bg_r, face_r=face_r, bg_b=bg_b, face_b=face_b)


# --------------------------------------------------------------------------------------------- spec

@dataclass
class TrackSpec:
    kind: str
    region: tuple
    start: float = 0.0           # flip: degrees
    end: float = 180.0
    families: tuple = DEFAULT_FAMILIES
    clock: str = 'vsync'
    frame_period_ms: float = FRAME_PERIOD_MS
    timestamp_sigma_ms: float = 2.0   # host timestamp jitter (1-sigma); bounds the vsync tick window
    holdout: tuple | None = None  # None: ('r03',) when there are at least 3 repeats
    gap_factor: float = 1.5
    outlier_px: float = 3.0
    rms_px: float = 1.0
    max_px: float = 2.5
    max_flagged_frames: int = 0
    min_repeats: int = 2
    axis: float = 0.5
    fit_axis: bool = False
    min_height_px: float = 0.5
    edge_margin_px: float = 2.0
    motion_threshold_px: float = 1.0
    t0_kind: str | None = None    # 'injection' or 'pixel_onset' (#124); passed through
    px_per_logical: float = 1.0
    levels: Levels | None = None
    band_fraction: float = 0.5

    @classmethod
    def from_json(cls, obj: dict) -> 'TrackSpec':
        if not isinstance(obj, dict):
            raise ToolError('config_invalid', 'Track spec must be a JSON object.')
        known = set(cls.__dataclass_fields__) | {'acceptance', 'start_deg', 'end_deg', 'comment', 'truth'}
        unknown = sorted(set(obj) - known)
        if unknown:
            raise ToolError('config_invalid', f'Unknown track spec keys {unknown}.', known=sorted(known))
        o = dict(obj)
        o.pop('comment', None)
        o.pop('truth', None)
        if 'start_deg' in o:
            o['start'] = o.pop('start_deg')
        if 'end_deg' in o:
            o['end'] = o.pop('end_deg')
        acc = o.pop('acceptance', {}) or {}
        for key in ('rms_px', 'max_px', 'max_flagged_frames', 'min_repeats'):
            if key in acc:
                o[key] = acc[key]
        if o.get('kind') not in KINDS:
            raise ToolError('config_invalid', f'Track spec kind must be one of {list(KINDS)}.')
        if o.get('clock', 'vsync') not in CLOCKS:
            raise ToolError('config_invalid', f'Track spec clock must be one of {list(CLOCKS)}.')
        region = o.get('region')
        if not (isinstance(region, (list, tuple)) and len(region) == 4):
            raise ToolError('config_invalid', 'Track spec needs region [x, y, w, h] in capture pixels.')
        o['region'] = tuple(float(v) for v in region)
        if 'families' in o:
            o['families'] = tuple(o['families'])
            for name in o['families']:
                family(name)
        if o.get('holdout') is not None:
            o['holdout'] = tuple(o['holdout'])
        if o.get('levels') is not None:
            lv = o['levels']
            o['levels'] = Levels(**lv) if isinstance(lv, dict) else Levels(*lv)
        if o.get('t0_kind') not in (None, 'injection', 'pixel_onset'):
            raise ToolError('config_invalid', "t0_kind must be 'injection' or 'pixel_onset'.")
        try:
            return cls(**o)
        except TypeError as exc:
            raise ToolError('config_invalid', f'Invalid track spec: {exc}') from exc


# --------------------------------------------------------------------------------------------- extraction driver

@dataclass
class Frame:
    t_ms: float
    repeat: str
    image: object = None     # PIL image, or None with `path`
    path: str | None = None

    def load(self):
        if self.image is not None:
            return self.image
        from PIL import Image
        with Image.open(self.path) as im:
            return im.convert('RGB')


def observe(frames: list[Frame], spec: TrackSpec) -> tuple[list[Observation], dict]:
    """Extract features from every frame. Geometry, band and levels come from each repeat's first (rest) frame."""
    _require_pillow()
    by_repeat: dict[str, list[Frame]] = {}
    for f in sorted(frames, key=lambda f: (f.repeat, f.t_ms)):
        by_repeat.setdefault(f.repeat, []).append(f)
    if not by_repeat:
        raise ToolError('usage', 'No frames to track.')
    first = {rid: fs[0].load() for rid, fs in by_repeat.items()}
    last = {rid: fs[-1].load() for rid, fs in by_repeat.items()}
    probe_levels = spec.levels or Levels()
    extents = [rest_extent(img, spec.region, probe_levels) for img in first.values()]
    extent = {k: statistics.median(e[k] for e in extents) for k in extents[0]}
    if spec.levels is None:
        cands = [estimate_levels(first[rid], spec.region, extent, last[rid] if spec.kind == 'slide' else None)
                 for rid in by_repeat]
        levels = Levels(*(statistics.median(getattr(c, f) for c in cands) for f in ('bg_r', 'face_r', 'bg_b', 'face_b')))
        extent = {k: statistics.median(e[k] for e in (rest_extent(img, spec.region, levels) for img in first.values()))
                  for k in extent}
    else:
        levels = spec.levels
    band = band_for(extent, spec.band_fraction)
    obs = []
    for rid, fs in by_repeat.items():
        for i, f in enumerate(fs):
            o = Observation(t_ms=float(f.t_ms), repeat=rid, index=i, file=f.path)
            try:
                img = f.load()
            except Exception as exc:  # noqa: BLE001 - an unreadable frame is reported, not fatal
                o.problem = f'unreadable: {type(exc).__name__}: {exc}'
                obs.append(o)
                continue
            if spec.kind == 'flip':
                feats = extract_flip(img, spec.region, band, levels, spec.min_height_px, spec.edge_margin_px)
            else:
                feats = extract_slide(img, spec.region, band, levels)
            for k, v in feats.items():
                setattr(o, k, v)
            obs.append(o)
    info = {'extent': {k: round(v, 4) for k, v in extent.items()}, 'band': list(band),
            'levels': {k: round(v, 3) for k, v in levels.__dict__.items()}}
    return obs, info


# --------------------------------------------------------------------------------------------- fitting

def _signal(o: Observation, kind: str):
    return (o.height, o.upper) if kind == 'flip' else (o.front, None)


def onset_settle(obs: list[Observation], kind: str, threshold: float) -> tuple[float | None, float | None, str | None]:
    """Pixel onset and settle estimates of one repeat (midpoints between bracketing frames), or a rejection reason."""
    if len(obs) < 3:
        return None, None, 'fewer than 3 frames'
    first, last = _signal(obs[0], kind), _signal(obs[-1], kind)

    def moved(o, ref):
        v, u = _signal(o, kind)
        if abs(v - ref[0]) > threshold:
            return True
        if ref[1] is not None:
            return u is None or abs(u - ref[1]) > threshold
        return False

    moving = [i for i, o in enumerate(obs) if moved(o, first)]
    if not moving:
        return None, None, 'no motion detected'
    j = moving[0]
    if j == 0:
        return None, None, 'first frame is not at rest (capture starts after onset)'
    unsettled = [i for i, o in enumerate(obs) if moved(o, last)]
    m = unsettled[-1] if unsettled else j
    if m >= len(obs) - 1:
        return None, None, 'last frame is not at rest (capture ends before settle)'
    return (obs[j - 1].t_ms + obs[j].t_ms) / 2, (obs[m].t_ms + obs[m + 1].t_ms) / 2, None


def gap_reason(times: list[float], window: tuple[float, float], median_interval: float, factor: float,
               edges: bool = True) -> str | None:
    """Evidence rule: reject a repeat with a capture gap over factor x the median interval inside the motion window.

    With `edges`, a capture that does not cover the whole window is rejected too.
    """
    w0, w1 = window
    if edges and times[0] > w0:
        return 'capture starts after the motion window opens'
    if edges and times[-1] < w1:
        return 'capture ends before the motion window closes'
    limit = factor * median_interval
    for a, b in zip(times, times[1:]):
        if b > w0 and a < w1 and b - a > limit:
            return f'capture gap {b - a:.1f} ms inside the motion window exceeds {factor:g}x the median interval ({median_interval:.1f} ms)'
    return None


class _Problem:
    """Residuals of one family over a set of repeats. Parameter vector: shared, then one per repeat."""

    def __init__(self, kind, fam: Family, repeats: dict, spec: TrackSpec, clock: str, fixed_shared=None,
                 anchors=None, assign=None):
        self.kind, self.fam, self.spec, self.clock = kind, fam, spec, clock
        self.ids = list(repeats)
        self.repeats = repeats
        self.P = spec.frame_period_ms
        if kind == 'flip':
            geo = ['k', 'top', 'height', 'width'] + (['axis'] if spec.fit_axis else [])
        else:
            geo = ['f_start', 'f_end', 'tile_height']
        self.shared_names = ['T', *fam.params, *geo]
        self.local_name = 't0' if clock == 'continuous' else 'phase'
        self.fixed_shared = fixed_shared        # list, or None when shared parameters are free
        self.anchors = anchors or {}            # vsync: host anchor per repeat (continuous t0)
        self.assign = assign or {}              # vsync: tick index per frame, per repeat

    # parameter vector helpers
    def n_shared(self):
        return 0 if self.fixed_shared is not None else len(self.shared_names)

    def split(self, x):
        if self.fixed_shared is not None:
            return list(self.fixed_shared), list(x)
        ns = len(self.shared_names)
        return list(x[:ns]), list(x[ns:])

    def named(self, shared):
        return dict(zip(self.shared_names, shared))

    def groups(self):
        ns = self.n_shared()
        return [None] * ns + [{k} for k in range(len(self.ids))]

    # model
    def value(self, sh: dict, tau: float) -> float:
        p = self.fam(tau / sh['T'], [sh[n] for n in self.fam.params]) if sh['T'] > 0 else 1.0
        if self.kind == 'flip':
            return self.spec.start + (self.spec.end - self.spec.start) * p
        return p

    def predict(self, sh: dict, tau: float):
        v = self.value(sh, tau)
        if self.kind == 'flip':
            return flip_edges(v, sh['top'], sh['height'], sh['width'], sh.get('axis', self.spec.axis), sh['k'])
        return slide_front(v, sh['f_start'], sh['f_end'], sh['tile_height'])

    def frame_residuals(self, sh: dict, o: Observation, tau: float) -> list[float]:
        if self.kind == 'flip':
            pu, pl, wu, wl = self.predict(sh, tau)
            if o.upper is None:
                return [(pl - pu) - o.height]
            r = [pu - o.upper, pl - o.lower]
            if o.w_upper is not None:
                r += [wu - o.w_upper, wl - o.w_lower]
            return r
        r = [self.predict(sh, tau) - o.front]
        if self.fixed_shared is None:
            r.append(sh['tile_height'] - o.height)
        return r

    def tau(self, k: int, i: int, o: Observation, loc: float) -> float:
        if self.clock == 'continuous':
            return o.t_ms - loc
        return loc + self.assign[self.ids[k]][i] * self.P

    def fun(self, x, blocks):
        shared, locs = self.split(x)
        sh = self.named(shared)
        out = []
        for k, rid in enumerate(self.ids):
            if blocks is not None and k not in blocks:
                out.append(None)
                continue
            res = []
            for i, o in enumerate(self.repeats[rid]):
                res += self.frame_residuals(sh, o, self.tau(k, i, o, locs[k]))
            out.append(res)
        return out

    def bounds(self, spec: TrackSpec):
        lo, hi, step = [], [], []
        if self.fixed_shared is None:
            for n in self.shared_names:
                if n == 'T':
                    lo.append(20.0), hi.append(5000.0), step.append(0.01)
                elif n in self.fam.params:
                    i = self.fam.params.index(n)
                    lo.append(self.fam.lower[i]), hi.append(self.fam.upper[i]), step.append(1e-5)
                elif n == 'k':
                    lo.append(0.0), hi.append(1.0 / (0.6 * self._height_guess)), step.append(1e-8)
                elif n == 'axis':
                    lo.append(0.05), hi.append(0.95), step.append(1e-5)
                elif n == 'f_start':   # front height cannot exceed the tile: no hidden clamped head
                    lo.append(0.0), hi.append(self._height_guess), step.append(1e-4)
                elif n == 'f_end':     # nor go below zero: a clamped tail would make T unidentifiable
                    lo.append(0.0), hi.append(self._height_guess), step.append(1e-4)
                else:
                    lo.append(-1e6), hi.append(1e6), step.append(1e-4)
        for _ in self.ids:
            if self.clock == 'continuous':
                lo.append(-math.inf), hi.append(math.inf), step.append(0.01)
            else:
                lo.append(-2 * self.P), hi.append(3 * self.P), step.append(0.01)
        return lo, hi, step

    _height_guess = 100.0

    def solve(self, x0, max_iter=100):
        lo, hi, step = self.bounds(self.spec)
        return least_squares(self.fun, x0, lower=lo, upper=hi, step=step, groups=self.groups(), max_iter=max_iter)

    # vsync assignment (Viterbi over n near the nominal tick, non-decreasing)
    def assign_repeat(self, sh: dict, rid: str, phase: float) -> list[int]:
        """Tick index per frame minimising the pixel residual, non-decreasing in capture order.

        Candidates are the ticks within half a tick plus 3 sigma of timestamp
        jitter of the nominal one; the current assignment is preferred on ties.
        """
        frames = self.repeats[rid]
        anchor = self.anchors[rid]
        current = self.assign.get(rid)
        half = self.P / 2 + 3.0 * self.spec.timestamp_sigma_ms
        prev = None   # dict n -> (cost, path)
        for i, o in enumerate(frames):
            # Staleness window: the shown tick is at most half a tick (plus timestamp jitter) from the nominal
            # one. This pins the time scale to the period: without it, at 20 fps (3 ticks per frame) the
            # assignment could stretch time and trade it against T.
            x = (o.t_ms - anchor - phase) / self.P
            base = round(x)
            cands = {n for n in range(base - 2, base + 3) if abs(x - n) * self.P <= half} or {base}
            keep = current[i] if current is not None and current[i] in cands else None
            cur = {}
            for n in sorted(cands):
                c = sum(v * v for v in self.frame_residuals(sh, o, phase + n * self.P))
                c += 0.0 if n == keep else 1e-9 * (1 + abs(n - base))
                if prev is None:
                    cur[n] = (c, [n])
                    continue
                best = None
                for pn, (pc, path) in prev.items():
                    if pn <= n and (best is None or pc < best[0]):
                        best = (pc, path)
                if best is None:   # no non-decreasing predecessor: allow it, heavily penalised
                    pn, (pc, path) = min(prev.items(), key=lambda kv: kv[1][0])
                    best = (pc + 1e6, path)
                cur[n] = (best[0] + c, best[1] + [n])
            prev = cur
        return min(prev.values(), key=lambda v: v[0])[1]

    def reanchor(self, rid: str, phase: float, T: float):
        """Re-centre the host anchor on the assignment so the nominal tick tracks the fitted phase."""
        pts = [o.t_ms - (phase + n * self.P) for o, n in zip(self.repeats[rid], self.assign[rid])
               if 0.0 < phase + n * self.P < T]
        if pts:
            self.anchors[rid] = statistics.fmean(pts)


@dataclass
class FamilyFit:
    family: Family
    clock: str
    shared: dict
    locals: dict              # repeat -> t0 (continuous) or phase (vsync)
    anchors: dict             # repeat -> continuous t0 (host anchor)
    assign: dict              # vsync: repeat -> tick indices
    rss: float
    n: int
    p: int
    stderr: dict
    correlation: dict
    converged: bool
    residuals: dict           # repeat -> list of per-frame residual lists

    @property
    def rms(self):
        return math.sqrt(self.rss / self.n) if self.n else 0.0

    @property
    def max_abs(self):
        return max((abs(v) for rs in self.residuals.values() for r in rs for v in r), default=0.0)

    @property
    def bic(self):
        return self.n * math.log(max(self.rss, 1e-300) / self.n) + self.p * math.log(self.n)

    def tau(self, rid: str, i: int, o: Observation, P: float) -> float:
        if self.clock == 'continuous':
            return o.t_ms - self.locals[rid]
        return self.locals[rid] + self.assign[rid][i] * P


def _geometry_init(kind, repeats: dict, spec: TrackSpec) -> dict:
    rest = [fs[0] for fs in repeats.values()] + [fs[1] for fs in repeats.values() if len(fs) > 1]
    if kind == 'flip':
        ok = [o for o in rest if o.upper is not None]
        widths = [w for o in ok for w in (o.w_upper, o.w_lower) if w is not None]
        return {'k': 0.5 / max(statistics.median(o.height for o in ok), 1.0),
                'top': statistics.median(o.upper for o in ok),
                'height': statistics.median(o.lower - o.upper for o in ok),
                'width': statistics.median(widths) if widths else 100.0, 'axis': spec.axis}
    ends = [fs[-1] for fs in repeats.values()]
    return {'f_start': statistics.median(o.front for o in rest), 'f_end': statistics.median(o.front for o in ends),
            'tile_height': statistics.median(o.height for o in rest)}


def _vsync_refine_once(vp: '_Problem', shared: list, scan: int = 8, rounds: int = 12, span: int = 6):
    """Tick assignment and phase per repeat (scan), then alternate LM and re-assignment; returns the best LsqResult.

    The scan covers +-`span` ticks of anchor shift (half-tick steps) times
    `scan` lattice phases in [0, P), so a
    start whose t0 is several ticks off (the continuous fit at 20 fps carries
    up to a tick of staleness noise per frame, and flat-tailed easings let t0
    slide along a T/shape valley) still finds its alignment. Each round is
    monotone (LM never increases the RSS; re-assignment keeps the current
    assignment as a candidate), and the best state is kept.
    """
    free_shared = vp.fixed_shared is None
    sh = vp.named(shared)
    T = sh['T']
    phases = []
    for k, rid in enumerate(vp.ids):
        anchor0 = vp.anchors[rid]
        frames = vp.repeats[rid]
        memo = {}

        def cost(idx, i, n, frames=frames, memo=memo):
            key = (idx, i, n)
            if key not in memo:
                memo[key] = sum(v * v for v in vp.frame_residuals(sh, frames[idx], i * vp.P / scan + n * vp.P))
            return memo[key]

        cells = []
        for j in range(-2 * span, 2 * span + 1):            # coarse alignment: anchor shifts of half a tick
            anchor = anchor0 + j * vp.P / 2
            for i in range(scan):                            # lattice phase
                ph = i * vp.P / scan
                rss = sum(cost(idx, i, round((o.t_ms - anchor - ph) / vp.P)) for idx, o in enumerate(frames))
                cells.append((rss, ph, anchor))
        cells.sort(key=lambda c: c[0])
        best_trial = None
        for _, ph, anchor in cells[:6]:                      # Viterbi only on the best cells
            vp.anchors[rid] = anchor
            vp.assign.pop(rid, None)
            a = vp.assign_repeat(sh, rid, ph)
            rss = sum(v * v for o, n in zip(frames, a) for v in vp.frame_residuals(sh, o, ph + n * vp.P))
            if best_trial is None or rss < best_trial[0]:
                best_trial = (rss, ph, a, anchor)
        rss, ph, a, anchor = best_trial
        vp.assign[rid], vp.anchors[rid] = a, anchor
        vp.reanchor(rid, ph, T)
        phases.append(ph)
    x = (list(shared) if free_shared else []) + phases
    best = None
    for r in range(rounds + 1):
        last = r == rounds
        # Short LM rounds: re-assignment moves along a T/shape valley faster than LM alone.
        res = vp.solve(x, max_iter=200 if last else 40)
        x = list(res.x)
        if best is None or res.rss < best[0].rss - 1e-12:
            best = (res, {r: list(v) for r, v in vp.assign.items()}, dict(vp.anchors))
        sh2, ph2 = vp.split(x)
        named = vp.named(sh2)
        changed = False
        for k, rid in enumerate(vp.ids):
            # Keep the phase in [0, P): shift whole ticks into the assignment (tau unchanged), so the
            # phase bound never pins a repeat that needs to move along a T/shape valley.
            shift = math.floor(ph2[k] / vp.P)
            if shift:
                ph2[k] -= shift * vp.P
                vp.assign[rid] = [n + shift for n in vp.assign[rid]]
                x[len(x) - len(vp.ids) + k] = ph2[k]
                changed = True
            vp.reanchor(rid, ph2[k], named['T'])
            a = vp.assign_repeat(named, rid, ph2[k])
            if a != vp.assign[rid]:
                vp.assign[rid], changed = a, True
        if last:
            break
        if not changed:
            if res.converged:
                break
            rounds = r + 1   # assignment stable but LM was cut short: one final full polish
    res, assign, anchors = best
    vp.assign, vp.anchors = assign, anchors
    return res


def _vsync_refine(vp: '_Problem', shared: list, passes: int = 2):
    """`_vsync_refine_once`, then again from its result: the second alignment scan uses the refined shape, which
    rescues a repeat whose first scan (with the continuous fit's rough shape) locked onto a wrong alignment."""
    res = _vsync_refine_once(vp, shared)
    state = (res, {r: list(v) for r, v in vp.assign.items()}, dict(vp.anchors))
    for _ in range(passes - 1):
        sh, _ = vp.split(res.x)
        anchors0 = dict(vp.anchors)
        again = _vsync_refine_once(vp, list(sh) if vp.fixed_shared is None else vp.fixed_shared)
        if again.rss < state[0].rss - 1e-9:
            state = (again, {r: list(v) for r, v in vp.assign.items()}, dict(vp.anchors))
            res = again
        else:
            vp.anchors = anchors0
            break
    res, vp.assign, vp.anchors = state
    return res


def _fit_family(kind, fam: Family, repeats: dict, spec: TrackSpec, onsets: dict, duration0: float,
                geo0: dict) -> FamilyFit:
    """Continuous multi-start fit, then (clock 'vsync') tick assignment and refinement."""
    prob = _Problem(kind, fam, repeats, spec, 'continuous')
    prob._height_guess = geo0.get('height', geo0.get('tile_height', 100.0))
    geo_names = prob.shared_names[1 + len(fam.params):]
    # Multi-start: score a grid of starts by their initial RSS, polish the best few briefly, refine the best.
    grid = []
    for mult in (0.7, 0.85, 1.0, 1.2, 1.45, 1.8):
        for ep in fam.starts:
            for shift in (0.0, -0.15, -0.3):
                T = duration0 * mult
                x0 = [T, *ep, *[geo0[n] for n in geo_names]] + [onsets[rid] + shift * T for rid in prob.ids]
                grid.append((sum(v * v for b in prob.fun(x0, None) for v in b), x0))
    grid.sort(key=lambda g: g[0])
    short = sorted((prob.solve(x0, max_iter=8) for _, x0 in grid[:6]), key=lambda r: r.rss)
    fines = []
    for res in short:
        if any(abs(res.x[0] - f.x[0]) < 0.05 * f.x[0] for f in fines):
            continue
        if fines and res.rss > 3.0 * min(f.rss for f in fines):
            break
        fines.append(prob.solve(res.x, max_iter=100))
        if len(fines) >= 3:
            break
    fines.sort(key=lambda r: r.rss)
    best = fines[0]
    shared, locs = prob.split(best.x)
    anchors = dict(zip(prob.ids, locs))
    result_x, result, clock, assign = best.x, best, 'continuous', {}
    if spec.clock == 'vsync':
        # The continuous fit carries up to a tick of staleness noise per frame, so at 20 fps it cannot tell
        # points along a T/shape valley apart; the vsync fit can. Refine from each distinct-T candidate.
        starts = [best.x] + [r.x for r in short]
        x_raw = next(x0 for _, x0 in grid if abs(x0[0] - duration0) < 1e-9)   # onset-settle duration, first start
        starts.append(x_raw)
        distinct = []
        for x in starts:
            if all(abs(x[0] - d[0]) > 0.15 * d[0] for d in distinct):
                distinct.append(x)
            if len(distinct) >= 4:
                break
        chosen = None
        for cx in distinct:
            c_shared, c_locs = prob.split(cx)
            vp = _Problem(kind, fam, repeats, spec, 'vsync', anchors=dict(zip(prob.ids, c_locs)))
            vp._height_guess = prob._height_guess
            res = _vsync_refine(vp, c_shared)
            if chosen is None or res.rss < chosen[0].rss:
                chosen = (res, vp, dict(zip(prob.ids, c_locs)))
        res, vp, anchors = chosen
        result_x, result, clock, assign, prob = res.x, res, 'vsync', dict(vp.assign), vp
    shared, locs = prob.split(result_x)
    names = prob.shared_names + [f'{prob.local_name}:{rid}' for rid in prob.ids]
    stderr = {n: s for n, s in zip(names, result.stderr)}
    corr = {}
    if result.correlation:
        for a, na in enumerate(prob.shared_names):
            for b, nb in enumerate(prob.shared_names):
                if b > a and result.correlation[a][b] is not None:
                    corr[f'{na}~{nb}'] = result.correlation[a][b]
    blocks = prob.fun(result_x, None)
    sh = prob.named(shared)
    per = {}
    for k, rid in enumerate(prob.ids):
        per[rid] = [prob.frame_residuals(sh, o, prob.tau(k, i, o, locs[k])) for i, o in enumerate(repeats[rid])]
    return FamilyFit(family=fam, clock=clock, shared=sh, locals=dict(zip(prob.ids, locs)), anchors=anchors,
                     assign=assign, rss=result.rss, n=result.n, p=len(result_x), stderr=stderr, correlation=corr,
                     converged=result.converged, residuals=per)


def _fit_local(kind, fit: FamilyFit, rid: str, frames: list[Observation], spec: TrackSpec, onset: float) -> dict:
    """Held-out repeat: shape frozen, only its clock parameter (and tick assignment) fitted."""
    shared = [fit.shared[n] for n in _Problem(kind, fit.family, {rid: frames}, spec, 'continuous').shared_names]
    T = fit.shared['T']
    cp = _Problem(kind, fit.family, {rid: frames}, spec, 'continuous', fixed_shared=shared)
    best = min((cp.solve([onset + s * T], max_iter=100) for s in (0.0, -0.1, -0.25, 0.1)), key=lambda r: r.rss)
    t0 = best.x[0]
    if fit.clock == 'continuous':
        res, prob, x = best, cp, best.x
    else:
        vp = _Problem(kind, fit.family, {rid: frames}, spec, 'vsync', fixed_shared=shared, anchors={rid: t0})
        res = _vsync_refine(vp, shared)
        prob, x = vp, res.x
    per = [prob.frame_residuals(prob.named(shared), o, prob.tau(0, i, o, x[0])) for i, o in enumerate(frames)]
    vals = [abs(v) for r in per for v in r]
    out = {'rms_px': math.sqrt(sum(v * v for v in vals) / len(vals)) if vals else 0.0, 'max_px': max(vals, default=0.0),
           'residuals': per, 'local': x[0], 'anchor': t0}
    if fit.clock == 'vsync':
        out['assign'] = prob.assign[rid]
    return out


def _host_t0(fit_clock: str, local: float, frames: list[Observation], assign, T: float, P: float):
    """Host time of animation start (plus capture latency) and its 1-sigma uncertainty."""
    if fit_clock == 'continuous':
        return local, None
    pts = [o.t_ms - (local + n * P) for o, n in zip(frames, assign) if 0.0 < local + n * P < T]
    if not pts:
        return None, None
    return statistics.fmean(pts) - P / 2, math.sqrt(P * P / 12.0) / math.sqrt(len(pts))


def _intervals(repeats: dict) -> list[float]:
    return [b.t_ms - a.t_ms for fs in repeats.values() for a, b in zip(fs, fs[1:])]


def _r(v, nd=4):
    if v is None or (isinstance(v, float) and not math.isfinite(v)):
        return None
    return round(v, nd)


def fit_track(observations: list[Observation], spec: TrackSpec, *, info: dict | None = None) -> dict:
    """Fit every candidate family and return the JSON-serialisable report (see CONTRACT.md `track fit`)."""
    kind = spec.kind
    notes = []
    flagged = []
    all_repeats: dict[str, list[Observation]] = {}
    for o in sorted(observations, key=lambda o: (o.repeat, o.t_ms)):
        if o.problem:
            flagged.append({'repeat': o.repeat, 'index': o.index, 't_ms': _r(o.t_ms, 2), 'file': o.file,
                            'reason': o.problem})
            continue
        all_repeats.setdefault(o.repeat, []).append(o)
    if not all_repeats:
        raise ToolError('usage', 'No readable frames.')
    intervals = _intervals(all_repeats)
    med = statistics.median(intervals) if intervals else 0.0
    cap = {'median_interval_ms': _r(med, 3), 'fps': _r(1000.0 / med, 2) if med else None,
           'p10_interval_ms': _r(_quantile(intervals, 0.1), 3), 'p90_interval_ms': _r(_quantile(intervals, 0.9), 3),
           'max_interval_ms': _r(max(intervals, default=0.0), 3), 'timing_qualified': bool(med and med <= 25.0)}
    if not cap['timing_qualified']:
        notes.append({'code': 'timing_unqualified',
                      'message': 'Median capture rate is below 40 fps: per the evidence rules this capture qualifies '
                                 'behaviour, ordering and rest geometry only, not timing.'})
    holdout = spec.holdout if spec.holdout is not None else (('r03',) if len(all_repeats) >= 3 and 'r03' in all_repeats else ())
    rejected = {}
    onsets, settles = {}, {}
    for rid, fs in all_repeats.items():
        on, st, why = onset_settle(fs, kind, spec.motion_threshold_px)
        if why:
            rejected[rid] = why
            continue
        onsets[rid], settles[rid] = on, st
        gap = gap_reason([o.t_ms for o in fs], (fs[max(0, _index_before(fs, on))].t_ms, st), med, spec.gap_factor)
        if gap:
            rejected[rid] = gap
    families = [family(n) for n in spec.families]
    excluded: set = set()   # (repeat, index) of outlier frames
    fits: list[FamilyFit] = []
    for _ in range(3):
        fit_ids = [r for r in all_repeats if r not in rejected and r not in holdout]
        if len(fit_ids) < spec.min_repeats:
            raise ToolError('usage', f'Only {len(fit_ids)} usable repeat(s) to fit (need {spec.min_repeats}).',
                            rejected=rejected, holdout=list(holdout))
        repeats = {r: [o for o in all_repeats[r] if (r, o.index) not in excluded] for r in fit_ids}
        duration0 = statistics.median(settles[r] - onsets[r] for r in fit_ids)
        geo0 = _geometry_init(kind, repeats, spec)
        fits = sorted((_fit_family(kind, f, repeats, spec, onsets, duration0, geo0) for f in families),
                      key=lambda f: f.bic)
        best = fits[0]
        new_out = {(rid, repeats[rid][i].index) for rid, rs in best.residuals.items() for i, r in enumerate(rs)
                   if max(abs(v) for v in r) > spec.outlier_px}
        new_rej = {}
        for rid in fit_ids:
            t0, _ = _host_t0(best.clock, best.locals[rid], repeats[rid], best.assign.get(rid), best.shared['T'],
                             spec.frame_period_ms)
            if t0 is None:
                continue
            w0 = t0 + progress_time(best, 0.01)
            w1 = t0 + progress_time(best, 0.99)
            gap = gap_reason([o.t_ms for o in all_repeats[rid]], (w0, w1), med, spec.gap_factor, edges=False)
            if gap:
                new_rej[rid] = gap
        if not new_out - excluded and not new_rej:
            break
        excluded |= new_out
        rejected.update(new_rej)
    for rid, idx in sorted(excluded):
        o = next(o for o in all_repeats[rid] if o.index == idx)
        r = best.residuals.get(rid)
        flagged.append({'repeat': rid, 'index': idx, 't_ms': _r(o.t_ms, 2), 'file': o.file,
                        'reason': f'residual over {spec.outlier_px:g} px (outlier, excluded from the fit)'})
    best = fits[0]
    P = spec.frame_period_ms
    report_repeats = []
    for rid, fs in all_repeats.items():
        entry = {'id': rid, 'frames': len(fs), 'rejected': rid in rejected, 'holdout': rid in holdout}
        if rid in rejected:
            entry['reason'] = rejected[rid]
        elif rid in best.residuals:
            frames = repeats[rid]
            t0, t0u = _host_t0(best.clock, best.locals[rid], frames, best.assign.get(rid), best.shared['T'], P)
            vals = [abs(v) for r in best.residuals[rid] for v in r]
            entry.update(t0_ms=_r(t0, 3), t0_uncertainty_ms=_r(t0u, 3), rms_px=_r(_rms(vals)), max_px=_r(max(vals)))
            if best.clock == 'vsync':
                entry['phase_ms'] = _r(best.locals[rid], 3)
        report_repeats.append(entry)
    holdout_report = []
    for rid in holdout:
        if rid not in all_repeats or rid in rejected:
            continue
        frames = [o for o in all_repeats[rid]]
        h = _fit_local(kind, best, rid, frames, spec, onsets[rid])
        t0, t0u = _host_t0(best.clock, h['local'], frames, h.get('assign'), best.shared['T'], P)
        e = next(e for e in report_repeats if e['id'] == rid)
        e.update(t0_ms=_r(t0, 3), t0_uncertainty_ms=_r(t0u, 3), rms_px=_r(h['rms_px']), max_px=_r(h['max_px']))
        holdout_report.append({'id': rid, 'rms_px': _r(h['rms_px']), 'max_px': _r(h['max_px'])})
    face_mismatch = 0
    if kind == 'flip':
        for rid, fs in repeats.items():
            for i, o in enumerate(fs):
                th = _value_at(best, best.tau(rid, i, o, P), spec)
                if o.face and abs(((th % 360) + 360) % 360 - 90) > 3 and abs(((th % 360) + 360) % 360 - 270) > 3:
                    if o.face != visible_face(th):
                        face_mismatch += 1
    best_json = family_json(best, spec, P)
    reasons = []
    if best.rms > spec.rms_px:
        reasons.append(f'rms residual {best.rms:.3f} px > {spec.rms_px} px')
    if best.max_abs > spec.max_px:
        reasons.append(f'max residual {best.max_abs:.3f} px > {spec.max_px} px')
    for h in holdout_report:
        if h['rms_px'] > spec.rms_px or h['max_px'] > spec.max_px:
            reasons.append(f"held-out {h['id']} residual rms {h['rms_px']} / max {h['max_px']} px over acceptance")
    if len(flagged) > spec.max_flagged_frames:
        reasons.append(f'{len(flagged)} flagged frame(s) > {spec.max_flagged_frames}')
    if face_mismatch:
        reasons.append(f'{face_mismatch} frame(s) show the wrong face for the fitted angle')
    if not holdout_report:
        reasons.append('no held-out repeat confirmed (evidence rule: fit on the others, confirm on r03)')
    clock_check = _clock_check(best, repeats, spec) if best.clock == 'vsync' else None
    if clock_check and not clock_check['consistent']:
        reasons.append(f"tick period implied by the timestamps ({clock_check['period_implied_ms']} ms) disagrees with "
                       f"frame_period_ms ({clock_check['period_assumed_ms']} ms)")
    used = len(repeats)
    if used < spec.min_repeats:
        reasons.append(f'{used} usable repeat(s) < {spec.min_repeats}')
    uncertainty_ms = med if med else None
    return {
        'kind': kind, 'clock': spec.clock, 'frame_period_ms': _r(P, 4),
        'capture': cap,
        'frames': {'total': len(observations), 'used': sum(len(v) for v in repeats.values()),
                   'thin': sum(1 for fs in repeats.values() for o in fs if kind == 'flip' and o.upper is None),
                   'width_unmeasured': sum(1 for fs in repeats.values() for o in fs
                                           if kind == 'flip' and o.upper is not None and o.w_upper is None),
                   'flagged': flagged, 'face_mismatches': face_mismatch},
        'features': info or {},
        'repeats': report_repeats, 'holdout': holdout_report, 'clock_check': clock_check,
        'best': best_json,
        'families': [{'family': f.family.name, 'rms_px': _r(f.rms), 'max_px': _r(f.max_abs), 'bic': _r(f.bic, 2),
                      'duration_ms': _r(f.shared['T'], 3), 'easing': f.family.describe([f.shared[n] for n in f.family.params]),
                      'converged': f.converged} for f in fits],
        'acceptance': {'rms_px': spec.rms_px, 'max_px': spec.max_px, 'max_flagged_frames': spec.max_flagged_frames,
                       'passed': not reasons, 'reasons': reasons},
        'row_hints': {'source': 'tracked', 't0_kind': spec.t0_kind, 'uncertainty_ms': _r(uncertainty_ms, 3),
                      'uncertainty_px': _r(max(best.rms, best.max_abs / 2), 4),
                      'latency_claimed': spec.t0_kind == 'injection'},
        'notes': notes,
        '_fit': best,     # stripped before JSON output; used by gate checks
    }


def _clock_check(fit: FamilyFit, repeats: dict, spec: TrackSpec) -> dict | None:
    """Tick period implied by host timestamps: slope of t_ms on the assigned tick index, pooled within repeats.

    Only frames in motion count (their tick is fixed by pixels; rest frames
    take the nominal tick, which already assumes the period). Consistent when
    within 3 sigma plus 0.2% of the assumed period.
    """
    P = spec.frame_period_ms
    T = fit.shared['T']
    sxy = sxx = 0.0
    pts = []
    for rid, fs in repeats.items():
        ph = fit.locals[rid]
        xs = [(n, o.t_ms) for o, n in zip(fs, fit.assign[rid]) if 0.0 < ph + n * P < T]
        if len(xs) < 3:
            continue
        mn = statistics.fmean(n for n, _ in xs)
        mt = statistics.fmean(t for _, t in xs)
        pts += [(n - mn, t - mt) for n, t in xs]
    sxx = sum(dn * dn for dn, _ in pts)
    if len(pts) < 4 or sxx <= 0:
        return None
    sxy = sum(dn * dt for dn, dt in pts)
    slope = sxy / sxx
    res = [dt - slope * dn for dn, dt in pts]
    dof = max(1, len(pts) - len(repeats) - 1)
    se = math.sqrt(sum(r * r for r in res) / dof / sxx)
    return {'period_assumed_ms': _r(P, 4), 'period_implied_ms': _r(slope, 4), 'period_uncertainty_ms': _r(se, 4),
            'consistent': abs(slope - P) <= 3 * se + 0.002 * P, 'frames': len(pts)}


def _index_before(fs, t):
    i = 0
    for k, o in enumerate(fs):
        if o.t_ms < t:
            i = k
    return i


def _value_at(fit: FamilyFit, tau: float, spec: TrackSpec) -> float:
    sh = fit.shared
    p = fit.family(tau / sh['T'], [sh[n] for n in fit.family.params])
    return spec.start + (spec.end - spec.start) * p if spec.kind == 'flip' else p


def _quantile(vals, q):
    if not vals:
        return None
    s = sorted(vals)
    i = q * (len(s) - 1)
    lo = int(math.floor(i))
    hi = min(lo + 1, len(s) - 1)
    return s[lo] + (s[hi] - s[lo]) * (i - lo)


def _rms(vals):
    return math.sqrt(sum(v * v for v in vals) / len(vals)) if vals else 0.0


def family_json(fit: FamilyFit, spec: TrackSpec, P: float) -> dict:
    sh, se = fit.shared, fit.stderr
    comps: dict[str, list[float]] = {}
    for rs in fit.residuals.values():
        for r in rs:
            if spec.kind == 'flip':
                names = ['upper', 'lower', 'w_upper', 'w_lower'] if len(r) >= 2 else ['height_thin']
            else:
                names = ['front', 'tile_height']
            for n, v in zip(names, r):
                comps.setdefault(n, []).append(v)
    out = {'family': fit.family.name, 'clock': fit.clock, 'converged': fit.converged,
           'duration_ms': _r(sh['T'], 3), 'duration_uncertainty_ms': _r(se.get('T'), 3),
           'easing': fit.family.describe([sh[n] for n in fit.family.params]),
           'easing_uncertainty': {n: _r(se.get(n), 5) for n in fit.family.params},
           't10_ms': _r(progress_time(fit, 0.1), 3), 't50_ms': _r(progress_time(fit, 0.5), 3),
           't90_ms': _r(progress_time(fit, 0.9), 3),
           'span_10_90_ms': _r(progress_time(fit, 0.9) - progress_time(fit, 0.1), 3),
           'rms_px': _r(fit.rms), 'max_px': _r(fit.max_abs), 'bic': _r(fit.bic, 2),
           'residual_rms_by_component': {k: _r(_rms(v)) for k, v in comps.items()},
           'correlation': {k: _r(v, 4) for k, v in fit.correlation.items() if k.startswith('T~')},
           'uncertainty_note': 'formal 1-sigma from the fit covariance; residuals are correlated (quantisation, '
                               'tick staleness) so treat as optimistic; gate 1 gives the empirical error'}
    scale = spec.px_per_logical or 1.0
    if spec.kind == 'flip':
        k = sh['k']
        out['perspective'] = {'k_per_px': _r(k, 8), 'k_uncertainty': _r(se.get('k'), 8),
                              'd_px': _r(1.0 / k, 2) if k > 1e-9 else None,
                              'd_logical': _r(1.0 / k / scale, 2) if k > 1e-9 else None,
                              'd_uncertainty_px': _r(se['k'] / (k * k), 2) if k > 1e-9 and se.get('k') else None}
        out['geometry'] = {n: _r(sh[n], 4) for n in ('top', 'height', 'width')}
        out['geometry']['axis'] = _r(sh.get('axis', spec.axis), 5)
        out['start_deg'], out['end_deg'] = spec.start, spec.end
    else:
        out['geometry'] = {n: _r(sh[n], 4) for n in ('f_start', 'f_end', 'tile_height')}
    return out


def progress_time(fit: FamilyFit, q: float) -> float | None:
    """Local time at which the fitted progress first reaches q (well-conditioned compared with T itself)."""
    T = fit.shared['T']
    params = [fit.shared[n] for n in fit.family.params]
    return _first_crossing(lambda u: fit.family(u, params), q) * T


def _first_crossing(f, q):
    steps = 2000
    prev = f(0.0)
    for i in range(1, steps + 1):
        u = i / steps
        v = f(u)
        if (prev - q) * (v - q) <= 0 and v != prev:
            lo, hi = (i - 1) / steps, u
            for _ in range(50):
                mid = (lo + hi) / 2
                if (f(lo) - q) * (f(mid) - q) <= 0:
                    hi = mid
                else:
                    lo = mid
            return (lo + hi) / 2
        prev = v
    return 1.0


def curve(fit: FamilyFit, spec: TrackSpec, step_ms: float = 1.0, after_ms: float = 0.0) -> list[tuple[float, float]]:
    """The fitted shared curve, sampled from local time 0: (t_ms, value). Degrees for a flip, progress for a slide."""
    T = fit.shared['T']
    n = int(math.ceil((T + after_ms) / step_ms))
    return [(i * step_ms, _value_at(fit, i * step_ms, spec)) for i in range(n + 1)]


def public(report: dict) -> dict:
    """The report without internal objects (JSON-serialisable)."""
    return {k: v for k, v in report.items() if not k.startswith('_')}


# --------------------------------------------------------------------------------------------- gate 2 hook

def compare_to_probe(report: dict, spec: TrackSpec, probe: dict[str, list[tuple[float, float]]], *,
                     value_start: float | None = None, value_end: float | None = None,
                     tol_px: float = 1.0, tol_ms: float | None = None) -> dict:
    """GATE 2: tracker output against FidelityProbe ground truth through the real capture path.

    `probe` maps a repeat id to the probe's own series for that repeat,
    [(t_ms guest clock, value)]: PlaneProjection RotationX in degrees for a
    flip, or the content translate (px) for a slide. Plain series are taken
    so the hook does not depend on the motion-row schema (#124); map rows
    with `wpfidelity.motion.series(rows, node, prop)`.

    Math, per repeat k:
    - The probe value is converted to progress p = (v - value_start) /
      (value_end - value_start) (defaults: spec start/end for a flip, the
      series' first and last values for a slide).
    - The guest onset o_k is the shift that best aligns the tracker's fitted
      curve with the probe series, in **pixels**: both are pushed through the
      same forward model and fitted geometry, and the residual is the edge
      difference (1-D least squares, multi-start).
    - The host-guest clock offset is t0_k (tracker, host clock, including
      capture latency) minus o_k (guest). Its mean and spread across repeats
      are the clock offset and jitter gate 2 is meant to measure.
    - The probe's own duration is fitted with the tracker's easing family
      (progress residuals, dense samples), giving duration_error_ms.
    Passes when every repeat's max edge difference is <= tol_px and, if
    tol_ms is given, |duration_error_ms| <= tol_ms.
    """
    fit: FamilyFit = report['_fit']
    kind = spec.kind
    P = spec.frame_period_ms
    sh = fit.shared
    params = [sh[n] for n in fit.family.params]
    rep_t0 = {e['id']: e.get('t0_ms') for e in report['repeats']}

    def to_progress(v, vs, ve):
        return (v - vs) / (ve - vs) if ve != vs else 0.0

    def edges(p):
        if kind == 'flip':
            th = spec.start + (spec.end - spec.start) * p
            pu, pl, wu, wl = flip_edges(th, sh['top'], sh['height'], sh['width'], sh.get('axis', spec.axis), sh['k'])
            return (pu, pl, wu, wl)
        return (slide_front(p, sh['f_start'], sh['f_end'], sh['tile_height']),)

    out_rep = []
    all_prog = []
    for rid, series in probe.items():
        series = sorted(series)
        if len(series) < 3:
            raise ToolError('usage', f'Probe series for {rid} has fewer than 3 samples.')
        vs = value_start if value_start is not None else (spec.start if kind == 'flip' else series[0][1])
        ve = value_end if value_end is not None else (spec.end if kind == 'flip' else series[-1][1])
        prog = [(t, to_progress(v, vs, ve)) for t, v in series]
        all_prog.append((rid, prog))
        probe_edges = [(t, edges(p)) for t, p in prog]

        def fun(x, blocks, probe_edges=probe_edges):
            o = x[0]
            res = []
            for t, e in probe_edges:
                f = edges(fit.family((t - o) / sh['T'], params))
                res += [a - b for a, b in zip(f, e)]
            return [res]

        moving = [t for t, p in prog if 0.001 < p < 0.999]
        guess = (moving[0] if moving else prog[0][0])
        starts = [guess - s * sh['T'] for s in (0.0, 0.05, 0.15, 0.3)]
        best = min((least_squares(fun, [s], step=[0.01], max_iter=100) for s in starts), key=lambda r: r.rss)
        onset = best.x[0]
        diffs = [abs(v) for v in fun([onset], None)[0]]
        t0 = rep_t0.get(rid)
        out_rep.append({'id': rid, 'guest_onset_ms': _r(onset, 3),
                        'clock_offset_ms': _r(t0 - onset, 3) if t0 is not None else None,
                        'max_px': _r(max(diffs)), 'rms_px': _r(_rms(diffs))})
    offsets = [e['clock_offset_ms'] for e in out_rep if e['clock_offset_ms'] is not None]

    # Probe duration with the tracker's family: shared T and easing params, one onset per repeat.
    def pfun(x, blocks):
        T, ep, ons = x[0], x[1:1 + len(params)], x[1 + len(params):]
        out = []
        for k, (rid, prog) in enumerate(all_prog):
            if blocks is not None and k not in blocks:
                out.append(None)
                continue
            out.append([fit.family((t - ons[k]) / T, ep) - p for t, p in prog])
        return out

    x0 = [sh['T'], *params] + [e['guest_onset_ms'] for e in out_rep]
    lo = [20.0, *fit.family.lower] + [-math.inf] * len(out_rep)
    hi = [5000.0, *fit.family.upper] + [math.inf] * len(out_rep)
    pres = least_squares(pfun, x0, lower=lo, upper=hi, step=[0.01] + [1e-5] * len(params) + [0.01] * len(out_rep),
                         groups=[None] * (1 + len(params)) + [{k} for k in range(len(out_rep))], max_iter=200)
    probe_T = pres.x[0]
    max_px = max(e['max_px'] for e in out_rep)
    passed = max_px <= tol_px and (tol_ms is None or abs(fit.shared['T'] - probe_T) <= tol_ms)
    return {'repeats': out_rep,
            'clock_offset_mean_ms': _r(statistics.fmean(offsets), 3) if offsets else None,
            'clock_offset_jitter_ms': _r(statistics.pstdev(offsets), 3) if len(offsets) > 1 else None,
            'probe_fit': {'duration_ms': _r(probe_T, 3),
                          'easing': fit.family.describe(pres.x[1:1 + len(params)])},
            'tracker_duration_ms': _r(fit.shared['T'], 3),
            'duration_error_ms': _r(fit.shared['T'] - probe_T, 3),
            'max_px': max_px, 'tol_px': tol_px, 'tol_ms': tol_ms, 'passed': passed}
