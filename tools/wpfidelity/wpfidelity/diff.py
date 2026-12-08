"""Structured diff of a candidate pack against a reference pack and the source spec (#79).

Produces findings an agent can act on without looking at an image:

- **structure**: mapped nodes or motion series missing on either side.
- **geometry**: bounds of each part relative to its instance root (and the
  root's absolute bounds), border widths, resting opacity of colourless nodes.
- **motion**: per transition. Series are segmented at pointer release: while a
  pointer is down, motion follows the replayed input and is compared in
  absolute time; each free-running segment after release is onset-aligned and
  checked for duration, start delay and pointwise value (see motion.py and
  the design note on #79).
- **colour**: apparent colour, i.e. the colour times its effective opacity,
  composited over the page background, so a disabled state is one finding
  rather than a colour finding plus an opacity finding. Text foreground counts
  here.
- **text**: content, size, weight (font family suffixes such as "Segoe WP
  Light" are folded into the weight), baseline, and text bounds. Without
  Segoe WP in the candidate these are reported as `unverified` and never fail.
- **reference_disagrees**: the reference itself disagrees with spec.json.
  That needs a new capture or a spec fix, not a widget change.

Raw findings collapse to one per root cause before ranking (see `collapse`).
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

from . import easing, motion
from .components import Component
from .errors import ToolError
from .findings import Finding
from .pack import Pack
from .tolerances import EPSILON, Tolerances

MOTION_UNITS = {'translate_x': ('px', 'motion.px'), 'translate_y': ('px', 'motion.px'), 'x': ('px', 'motion.px'),
                'y': ('px', 'motion.px'), 'width': ('px', 'motion.px'), 'height': ('px', 'motion.px'),
                'opacity': ('opacity', 'motion.opacity'), 'scale_x': ('scale', 'motion.scale'),
                'scale_y': ('scale', 'motion.scale'), 'rotate': ('deg', 'motion.deg')}
FACE_WEIGHTS = (('Semilight', 350), ('Semibold', 600), ('Light', 300), ('Bold', 700), ('Black', 900))
# Native motion can start before the guest logs the release: the control acts
# on the input before Touch.FrameReported delivers the touch frame (2 ms for
# taps, up to 30 ms after a swipe in the captured packs), so free-running
# segments start this long before each release.
RELEASE_LOOKBACK_MS = 50.0
# Native samples are stamped with the Stopwatch when the rendering tick is
# read, but clustered ticks report the animation value of their frame, up to
# about 0.7 ms off that stamp (#69, #79). A native sample may therefore match
# anywhere within this window when compared with a curve.
TIMESTAMP_SLACK_MS = 1.0


def slack_error(curve, t: float, v: float) -> tuple[float, float]:
    """(error, curve value) of native sample (t, v) against curve(t'), |t' - t| <= slack."""
    lo, hi = curve(t - TIMESTAMP_SLACK_MS), curve(t + TIMESTAMP_SLACK_MS)
    mid = curve(t)
    low, high = min(lo, hi, mid), max(lo, hi, mid)
    if low <= v <= high:
        return 0.0, v
    nearest = low if v < low else high
    return abs(nearest - v), mid
HINT_EASINGS = [('linear', None), ('ExponentialEase out (exponent 6)', {'type': 'ExponentialEase', 'mode': 'EaseOut', 'Exponent': 6.0}),
                ('ExponentialEase out (exponent 10)', {'type': 'ExponentialEase', 'mode': 'EaseOut', 'Exponent': 10.0}),
                ('CubicEase out', {'type': 'CubicEase', 'mode': 'EaseOut'}),
                ('QuadraticEase out', {'type': 'QuadraticEase', 'mode': 'EaseOut'}),
                ('SineEase out', {'type': 'SineEase', 'mode': 'EaseOut'})]


@dataclass
class Check:
    """One comparison, passed or not. Scoring (#89) consumes these."""
    category: str
    unit: str
    error: float | None       # absolute error, None for non-numeric checks
    tolerance: float | None
    passed: bool
    verified: bool = True
    kind: str = 'value'


@dataclass
class Result:
    findings: list = field(default_factory=list)
    checks: list = field(default_factory=list)
    notes: list = field(default_factory=list)


# ---- small helpers ------------------------------------------------------------------

def parse_color(text: str) -> tuple[int, int, int, int]:
    v = int(text[1:], 16)
    return (v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255


def color_hex(argb) -> str:
    # Silverlight composites opacity by truncation: white at 0.3 over black
    # is #4C4C4C (76) in emulator stills, not 77 (#84). The 0.02 allowance
    # absorbs pack rounding (opacity is stored to 1e-4, about 0.013 levels).
    return '#' + ''.join(f'{max(0, min(255, math.floor(c + 0.02))):02X}' for c in argb)


def apparent(color: str, opacity: float, background: str) -> str:
    """Colour as seen: alpha times opacity, composited over an opaque background."""
    a, r, g, b = parse_color(color)
    _, br, bg, bb = parse_color(background)
    alpha = a / 255 * opacity
    return color_hex((255, r * alpha + br * (1 - alpha), g * alpha + bg * (1 - alpha), b * alpha + bb * (1 - alpha)))


def channel_delta(a: str, b: str) -> int:
    return max(abs(x - y) for x, y in zip(parse_color(a)[1:], parse_color(b)[1:]))


def normalize_font(family: str, weight: int) -> tuple[str, int]:
    """("Segoe WP Light", 400) -> ("Segoe WP", 300): a face name is a weight."""
    for suffix, w in FACE_WEIGHTS:
        if family.endswith(' ' + suffix) and weight == 400:
            return family[: -len(suffix) - 1], w
    return family, weight


def page_background(pack: Pack) -> str:
    return '#FF000000' if pack.meta['theme'] == 'dark' else '#FFFFFFFF'


def fmt(v) -> str:
    if isinstance(v, float):
        return f'{v:.2f}'.rstrip('0').rstrip('.') if abs(v) < 1e6 else str(v)
    return str(v)


def segments(ups: list[float], downs: list[float] = ()) -> list[tuple[float, float, float | None, bool]]:
    """(start, end, release time, driven) per motion segment.

    Driven segments follow the replayed input and are compared in absolute time: the one
    before the first release, and one from each later press (a second swipe, #113) to its
    release. Each release starts a free-running segment, onset-aligned, until the next press."""
    out = []
    lo, release, driven = -math.inf, None, True
    for i, up in enumerate(ups):
        out.append((lo, up - RELEASE_LOOKBACK_MS, release, driven))
        lo, release, driven = up - RELEASE_LOOKBACK_MS, up, False
        next_up = ups[i + 1] if i + 1 < len(ups) else math.inf
        press = next((d for d in downs if up < d < next_up), None)
        if press is not None:
            out.append((lo, press, release, False))
            lo, release, driven = press, None, True
    out.append((lo, math.inf, release, driven))
    return out


# ---- the diff -------------------------------------------------------------------------

class Differ:
    def __init__(self, component: Component, tolerances: Tolerances, spec: dict | None, target: str = 'tester'):
        self.component = component
        self.tol = tolerances
        self.spec = spec
        self.target = target
        self.result = Result()
        parts = component.mapping['parts']
        self.root_part = next((name for name, p in parts.items() if p['native'] == '.' or p['flutter'] == 'root:'), None)

    # -- recording -------------------------------------------------------------
    def check(self, *, scenario, category, node, prop, expected, actual, delta, unit, tol_key, source,
              t_ms=None, kind='value', hint=None, verified=True, message=None, error=None):
        """Record a numeric or equality check; emit a finding when it fails."""
        tolerance = self.tol[tol_key] if tol_key else None
        if error is None:
            error = abs(delta) if isinstance(delta, (int, float)) else None
        passed = (expected == actual) if error is None else error <= (tolerance or 0) + EPSILON
        self.result.checks.append(Check(category, unit, error, tolerance, passed, verified, kind))
        if passed:
            return
        finding = Finding(component=self.component.id, scenario=scenario, category=category, node=node, property=prop,
                          expected=expected, actual=actual, delta=delta, unit=unit, tolerance=tolerance, source=source,
                          message=message or f'{node}.{prop} expected {fmt(expected)} actual {fmt(actual)}'
                                             + (f' at t={fmt(t_ms)}ms' if t_ms is not None else ''),
                          t_ms=t_ms, kind=kind, target=self.target, hint=hint, unverified=not verified)
        waiver = self.tol.waiver_for(scenario, node, prop, delta if isinstance(delta, (int, float)) else None,
                                    self.target)
        if waiver:
            finding.waived, finding.waiver_reason = True, waiver.reason
        self.result.findings.append(finding)

    # -- static ----------------------------------------------------------------
    def static(self, scenario: str, ref: Pack, cand: Pack, font_verified: bool):
        self.require_method(ref)
        rnodes, cnodes = ref.nodes, cand.nodes
        bg = page_background(ref)
        mapping = self.component.mapping
        for node_id in self.component.node_ids():
            instance, part = node_id.split('.', 1)
            if node_id not in rnodes or node_id not in cnodes:
                missing = 'candidate' if node_id in rnodes else 'reference'
                if node_id not in rnodes and node_id not in cnodes:
                    missing = 'both'
                how = mapping['parts'][part]['flutter'] if missing != 'reference' else mapping['parts'][part]['native']
                self.check(scenario=scenario, category='structure', node=node_id, prop='present', expected=True,
                           actual=False, delta=None, unit='none', tol_key=None, kind='missing_node',
                           source=f'map.json parts.{part}',
                           message=f'{node_id} missing from the {missing} tree (looked up as {how!r})')
                # #89: a missing node scores 0 for every check it would have had.
                present = rnodes.get(node_id) or cnodes.get(node_id)
                if present is not None:
                    self._zero_checks(present, mapping['parts'][part]['checks'])
                continue
            r, c = rnodes[node_id], cnodes[node_id]
            checks = mapping['parts'][part]['checks']
            is_text = 'text' in checks and 'text' in r
            if 'bounds' in checks:
                self._bounds(scenario, instance, part, node_id, r, c, rnodes, cnodes, is_text, font_verified)
            # A field the reference has and the map checks, but the candidate does not
            # emit, is a finding: never skipped (#79).
            for f in ('fill', 'background', 'border', 'text'):
                if f in checks and f in r and f not in c:
                    self.check(scenario=scenario, category='structure', node=node_id, prop=f, expected=True,
                               actual=False, delta=None, unit='none', tol_key=None, kind='missing_field',
                               source='native:tree.json (measured)',
                               message=f'{node_id}.{f} is measured natively but the candidate does not report it '
                                       f'(the probe or adapter cannot see it)')
            colour_fields = [f for f in ('fill', 'background') if f in checks and f in r and f in c]
            for f in colour_fields:
                self._colour(scenario, node_id, f, r[f], r['opacity'], c[f], c['opacity'], bg)
            if 'border' in checks and 'border' in r and 'border' in c:
                self._colour(scenario, node_id, 'border_color', r['border']['color'], r['opacity'],
                             c['border']['color'], c['opacity'], bg)
                widths = max(abs(a - b) for a, b in zip(r['border']['widths'], c['border']['widths']))
                self.check(scenario=scenario, category='geometry', node=node_id, prop='border_widths',
                           expected=r['border']['widths'], actual=c['border']['widths'], delta=widths, unit='px',
                           tol_key='geometry.edge_px', source='native:tree.json (measured)', error=widths)
            if is_text and 'text' in c:
                self._text(scenario, instance, node_id, r, c, rnodes, cnodes, bg, font_verified)
            if not colour_fields and 'border' not in checks and not is_text:
                self.check(scenario=scenario, category='geometry', node=node_id, prop='opacity', expected=r['opacity'],
                           actual=c['opacity'], delta=c['opacity'] - r['opacity'], unit='opacity',
                           tol_key='geometry.opacity', source='native:tree.json (measured)')

    def _zero_checks(self, node: dict, checks: list):
        """Failed, finding-less checks standing in for those a missing node would have had."""
        is_text = 'text' in checks and 'text' in node
        cats = ['text' if is_text else 'geometry'] * 4
        for f in ('fill', 'background'):
            if f in checks and f in node:
                cats.append('colour')
        if 'border' in checks and 'border' in node:
            cats += ['colour', 'geometry']
        if is_text:
            cats += ['text'] * 4 + ['colour']
        for cat in cats:
            self.result.checks.append(Check(cat, 'none', None, None, False, True, 'missing_node'))

    def _origin(self, nodes, instance):
        root = nodes.get(f'{instance}.{self.root_part}') if self.root_part else None
        return (root['bounds'][0], root['bounds'][1]) if root else (0.0, 0.0)

    def _bounds(self, scenario, instance, part, node_id, r, c, rnodes, cnodes, is_text, font_verified):
        if part == self.root_part:
            ro, co = (0.0, 0.0), (0.0, 0.0)
            frame = 'page'
        else:
            ro, co = self._origin(rnodes, instance), self._origin(cnodes, instance)
            frame = f'{instance}.{self.root_part}'
        category, tol_key = ('text', 'text.bounds_px') if is_text else ('geometry', 'geometry.edge_px')
        rx, ry, rw, rh = r['bounds']
        cx, cy, cw, ch = c['bounds']
        for prop, expected, actual in (('x', rx - ro[0], cx - co[0]), ('y', ry - ro[1], cy - co[1]),
                                       ('width', rw, cw), ('height', rh, ch)):
            relative = prop in ('x', 'y') and frame != 'page'
            self.check(scenario=scenario, category=category, node=node_id, prop=prop, expected=round(expected, 4),
                       actual=round(actual, 4), delta=round(actual - expected, 4), unit='px', tol_key=tol_key,
                       source='native:tree.json (measured)', verified=font_verified or not is_text,
                       message=f'{node_id}.{prop}{" (relative to " + frame + ")" if relative else ""} '
                               f'expected {fmt(expected)} actual {fmt(actual)}')

    def _colour(self, scenario, node_id, prop, rcol, ropa, ccol, copa, bg, verified=True, category='colour'):
        expected, actual = apparent(rcol, ropa, bg), apparent(ccol, copa, bg)
        delta = channel_delta(expected, actual)
        self.check(scenario=scenario, category=category, node=node_id, prop=prop, expected=expected, actual=actual,
                   delta=delta, unit='levels', tol_key='colour.channel', source='native:tree.json (measured)',
                   verified=verified, error=delta,
                   message=f'{node_id}.{prop} apparent colour expected {expected} actual {actual} ({delta} levels)')

    def _text(self, scenario, instance, node_id, r, c, rnodes, cnodes, bg, verified):
        rt, ct = r['text'], c['text']
        self.check(scenario=scenario, category='text', node=node_id, prop='content', expected=rt['content'],
                   actual=ct['content'], delta=None, unit='none', tol_key=None, kind='content', verified=verified,
                   source='native:tree.json (measured)')
        self.check(scenario=scenario, category='text', node=node_id, prop='font_size', expected=rt['font_size'],
                   actual=ct['font_size'], delta=ct['font_size'] - rt['font_size'], unit='px', tol_key='text.size_px',
                   verified=verified, source='native:tree.json (measured)')
        rfam, rw = normalize_font(rt['font_family'], rt['font_weight'])
        _, cw = normalize_font(ct['font_family'], ct['font_weight'])
        self.check(scenario=scenario, category='text', node=node_id, prop='font_weight', expected=rw, actual=cw,
                   delta=cw - rw, unit='weight', tol_key='text.weight', verified=verified,
                   source=f'native:tree.json (measured; {rt["font_family"]!r} {rt["font_weight"]} -> {rfam} {rw})')
        if rt.get('baseline') is not None and ct.get('baseline') is not None:
            ro, co = self._origin(rnodes, instance), self._origin(cnodes, instance)
            expected, actual = rt['baseline'] - ro[1], ct['baseline'] - co[1]
            self.check(scenario=scenario, category='text', node=node_id, prop='baseline', expected=round(expected, 4),
                       actual=round(actual, 4), delta=round(actual - expected, 4), unit='px', tol_key='text.baseline_px',
                       verified=verified, source='native:tree.json (measured)',
                       message=f'{node_id}.baseline (relative to {instance}.{self.root_part}) '
                               f'expected {fmt(expected)} actual {fmt(actual)}')
        # Foreground is a colour check (it is visible regardless of the font).
        self._colour(scenario, node_id, 'foreground', rt['foreground'], r['opacity'], ct['foreground'], c['opacity'], bg)

    # -- motion ------------------------------------------------------------------
    def require_method(self, ref: Pack):
        """A shell component is compared with tracked references, a probe component with probe ones."""
        tracked = ref.meta['producer'].get('method') == 'tracked'
        if tracked != (self.component.kind == 'shell'):
            raise ToolError('pack_invalid', f'{self.component.id} is a {self.component.kind} component but the reference '
                            f'pack {ref.path.name} was {"tracked" if tracked else "probed"}: a shell component needs '
                            f'tracked references (producer.method "tracked") and a probe component probe ones.',
                            path=str(ref.path))

    def motion(self, scenario: str, ref: Pack, cand: Pack):
        self.require_method(ref)
        if ref.meta['producer'].get('method') == 'tracked':
            from . import diff_tracked   # measured from frames, with reference uncertainty (#129)
            return diff_tracked.compare(self, scenario, ref, cand)
        ups = sorted(i['t_ms'] for i in ref.inputs if i['event'] in ('up', 'cancel'))
        downs = sorted(i['t_ms'] for i in ref.inputs if i['event'] == 'down')
        cand_keys = set(motion.keys(cand.motion))
        for node_id, prop in motion.keys(ref.motion):
            if (node_id, prop) not in cand_keys:
                self.check(scenario=scenario, category='structure', node=node_id, prop=prop, expected='series',
                           actual=None, delta=None, unit='none', tol_key=None, kind='missing_series',
                           source='native:motion.jsonl', message=f'{node_id}.{prop} is animated natively but not sampled in the candidate')
                continue
            unit, tol_key = MOTION_UNITS.get(prop, ('px', 'motion.px'))
            rs, cs = motion.series(ref.motion, node_id, prop), motion.series(cand.motion, node_id, prop)
            for lo, hi, t_up, driven in segments(ups, downs):
                rseg = [p for p in rs if lo <= p[0] < hi]
                cseg = [p for p in cs if lo <= p[0] < hi]
                if not rseg:
                    continue
                if driven:
                    self._driven(scenario, node_id, prop, rseg, cs, unit, tol_key)
                else:
                    self._free(scenario, node_id, prop, t_up, rseg, cseg, cs, unit, tol_key)

    def _driven(self, scenario, node_id, prop, rseg, cs, unit, tol_key):
        """Before release: compare in absolute time (motion follows the replayed input)."""
        errs = [(abs(motion.value_at(cs, t) - v), t, v, motion.value_at(cs, t)) for t, v in rseg]
        err, t, v, a = max(errs)
        self.check(scenario=scenario, category='motion', node=node_id, prop=prop, expected=round(v, 4), actual=round(a, 4),
                   delta=round(a - v, 4), unit=unit, tol_key=tol_key, t_ms=round(t, 3), error=err, kind='tracking',
                   source='native:motion.jsonl (measured, pointer down)',
                   message=f'{node_id}.{prop} expected {fmt(v)} actual {fmt(a)} at t={fmt(t)}ms while the pointer is down')

    def _free(self, scenario, node_id, prop, t_release, rseg, cseg, cs, unit, tol_key):
        """After release: onset-aligned comparison of a free-running transition."""
        o_ref, o_cand = motion.onset(rseg), motion.onset(cseg) if cseg else None
        delay = (o_cand - o_ref) if (o_ref is not None and o_cand is not None) else 0.0
        curve = lambda x: motion.value_at(cs, x + delay)  # noqa: E731
        errs = [(*slack_error(curve, t, v), t, v) for t, v in rseg]
        err, a_worst, t_worst, v_worst = max(errs)
        s_ref, s_cand = motion.settle(rseg), motion.settle(cseg) if cseg else None
        d_ref = (s_ref - o_ref) if (s_ref is not None and o_ref is not None) else None
        d_cand = (s_cand - o_cand) if (s_cand is not None and o_cand is not None) else None
        start, end = rseg[0][1], rseg[-1][1]
        spec_sb = self._storyboard_for(node_id, prop, end)
        # Record every sub-check (for scoring), but emit only the most explanatory one.
        candidates = []
        if d_ref is not None and d_cand is not None:
            dd = d_cand - d_ref
            hint = (f'duration looks like {fmt(d_cand)} ms, spec says {fmt(spec_sb["duration_ms"])} ms'
                    if spec_sb else f'native transition takes {fmt(d_ref)} ms')
            candidates.append(('duration', dict(prop=prop, expected=round(d_ref, 3), actual=round(d_cand, 3),
                                                delta=round(dd, 3), unit='ms', tol_key='motion.duration_ms',
                                                hint=hint, t_ms=round(o_ref, 3),
                                                message=f'{node_id}.{prop} transition takes {fmt(d_cand)} ms, native {fmt(d_ref)} ms')))
        if o_ref is not None and o_cand is not None:
            lat_ref, lat_cand = o_ref - t_release, o_cand - t_release
            candidates.append(('delay', dict(prop=prop, expected=round(lat_ref, 3), actual=round(lat_cand, 3),
                                             delta=round(lat_cand - lat_ref, 3), unit='ms', tol_key='motion.delay_ms',
                                             t_ms=round(o_ref, 3),
                                             message=f'{node_id}.{prop} starts {fmt(lat_cand)} ms after release, native {fmt(lat_ref)} ms')))
        elif (o_ref is None) != (o_cand is None):
            moving = 'native' if o_ref is not None else 'candidate'
            candidates.append(('value', dict(prop=prop, expected=round(v_worst, 4), actual=round(a_worst, 4),
                                             delta=round(a_worst - v_worst, 4), unit=unit, tol_key=tol_key,
                                             t_ms=round(t_worst, 3), error=err,
                                             message=f'{node_id}.{prop}: only the {moving} side moves after release '
                                                     f'(expected {fmt(v_worst)} actual {fmt(a_worst)} at t={fmt(t_worst)}ms)')))
        if not any(k == 'value' for k, _ in candidates):
            hint = self._easing_hint(cseg, o_cand, d_cand, start, end, spec_sb) if o_cand is not None else None
            candidates.append(('value', dict(prop=prop, expected=round(v_worst, 4), actual=round(a_worst, 4),
                                             delta=round(a_worst - v_worst, 4), unit=unit, tol_key=tol_key,
                                             t_ms=round(t_worst, 3), error=err, hint=hint,
                                             message=f'{node_id}.{prop} expected {fmt(v_worst)} actual {fmt(a_worst)} '
                                                     f'at t={fmt(t_worst)}ms (onsets aligned)')))
        before = len(self.result.findings)
        emitted = False
        for kind, args in candidates:
            mark = len(self.result.findings)
            self.check(scenario=scenario, category='motion', node=node_id, kind=kind,
                       source='native:motion.jsonl (measured)', **args)
            if len(self.result.findings) > mark:
                if emitted:
                    self.result.findings.pop()  # one finding per transition: keep the first (most explanatory)
                emitted = True
        return len(self.result.findings) > before

    def _storyboard_for(self, node_id, prop, end_value):
        if not self.spec:
            return None
        part = node_id.split('.', 1)[1]
        for sb in self.spec['storyboards']:
            if sb['kind'] != 'generated_transition':
                continue
            for t in sb['targets']:
                if t['part'] == part and t['property'] == prop and isinstance(t.get('to'), (int, float)) \
                        and abs(t['to'] - end_value) < 0.01:
                    return sb
        return None

    def _easing_hint(self, cseg, onset, duration, start, end, spec_sb):
        if not duration or abs(end - start) < 1e-9:
            return None
        fits = []
        for name, ez in HINT_EASINGS:
            f = easing.from_spec(ez)
            err = max(abs(start + (end - start) * f(min(max((t - onset) / duration, 0), 1)) - v) for t, v in cseg)
            fits.append((err, name))
        best = min(fits)
        spec_name = None
        if spec_sb:
            ez = spec_sb['easing']
            spec_name = 'linear' if ez is None else f"{ez['type']} {ez.get('mode', 'EaseOut')}"
        if spec_name:
            return f'candidate curve fits {best[1]} (max {fmt(best[0])} px); spec says {spec_name} over {fmt(spec_sb["duration_ms"])} ms'
        return f'candidate curve fits {best[1]} (max {fmt(best[0])} px)'

    # -- three-way: reference against spec ---------------------------------------
    def reference_vs_spec(self, scenario: str, ref: Pack):
        if not self.spec:
            return
        base = {(v['part'], v['property']): v for v in self.spec['values']}
        for node_id, node in ref.nodes.items():
            instance, part = node_id.split('.', 1)
            values = self._state_values(instance, base)
            if node['opacity'] < 0.999 and values is base:
                continue  # disabled-state storyboards change these; spec values are the enabled rest state
            for prop, index in (('width', 2), ('height', 3)):
                spec_v = values.get((part, prop))
                if spec_v and isinstance(spec_v['value'], (int, float)):
                    self._spec_check(scenario, node_id, prop, spec_v, node['bounds'][index], 'geometry', 'px',
                                     'geometry.edge_px')
            for prop in ('background', 'fill'):
                spec_v = values.get((part, prop))
                if spec_v and prop in node and isinstance(spec_v['value'], str):
                    expected = ref.meta['accent'] if spec_v['value'] == 'accent' else spec_v['value']
                    if expected.startswith('#'):
                        delta = channel_delta(expected, node[prop])
                        self._spec_check(scenario, node_id, prop, spec_v, node[prop], 'colour', 'levels',
                                         'colour.channel', expected=expected, delta=delta)
            spec_b = values.get((part, 'border_thickness'))
            if spec_b and 'border' in node:
                delta = max(abs(a - b) for a, b in zip(spec_b['value'], node['border']['widths']))
                self._spec_check(scenario, node_id, 'border_widths', spec_b, node['border']['widths'], 'geometry', 'px',
                                 'geometry.edge_px', delta=delta)
        ups = sorted(i['t_ms'] for i in ref.inputs if i['event'] in ('up', 'cancel'))
        downs = sorted(i['t_ms'] for i in ref.inputs if i['event'] == 'down')
        for node_id, prop in motion.keys(ref.motion):
            rs = motion.series(ref.motion, node_id, prop)
            for lo, hi, _, driven in segments(ups, downs):
                if driven:
                    continue
                seg = [p for p in rs if lo <= p[0] < hi]
                o = motion.onset(seg) if seg else None
                if o is None:
                    continue
                start, end = seg[0][1], seg[-1][1]
                sb = self._storyboard_for(node_id, prop, end)
                if not sb or sb['duration_ms'] <= 0:
                    continue
                f = easing.from_spec(sb['easing'])
                duration = sb['duration_ms']
                curve = lambda x, f=f, o=o, d=duration, a=start, b=end: a + (b - a) * f(min(max((x - o) / d, 0), 1))  # noqa: E731
                errs = [(slack_error(curve, t, v)[0], t, v) for t, v in seg]
                err, t, v = max(errs)
                unit, tol_key = MOTION_UNITS.get(prop, ('px', 'motion.px'))
                ez = 'linear' if sb['easing'] is None else sb['easing']['type']
                self.check(scenario=scenario, category='motion', node=node_id, prop=prop, kind='reference_disagrees',
                           expected=round(v, 4), actual=round(v, 4), delta=round(err, 4), unit=unit, tol_key=tol_key,
                           t_ms=round(t, 3), error=err, source=f'spec:{sb["id"]}',
                           message=f'native {node_id}.{prop} deviates {fmt(err)} {unit} from the source storyboard '
                                   f'({fmt(sb["duration_ms"])} ms {ez}) at t={fmt(t)}ms: check the reference, not the widget')

    def _state_values(self, instance: str, base: dict) -> dict:
        """Spec values for an instance the fixture holds in a visual state (map.json instances.<i>.state,
        for example Disabled): the state storyboard's resolved `to` values override the template's base values."""
        state = self.component.mapping['instances'][instance].get('state')
        if not state:
            return base
        boards = [sb for sb in self.spec['storyboards'] if sb['kind'] == 'state' and sb['to'] == state]
        values = dict(base)
        for sb in boards:
            for t in sb['targets']:
                to = t.get('to')
                resolved = isinstance(to, (int, float)) or (isinstance(to, str) and (to.startswith('#') or to == 'accent'))
                if resolved:
                    values[(t['part'], t['property'])] = {
                        'part': t['part'], 'property': t['property'], 'value': t['to'],
                        'provenance': {**sb['provenance'], 'element': t.get('native_target') or t['part'],
                                       'attribute': f"{sb['to']} {t.get('native_property') or t['property']}"}}
        return values

    def _spec_check(self, scenario, node_id, prop, spec_v, actual, category, unit, tol_key, expected=None, delta=None):
        expected = spec_v['value'] if expected is None else expected
        if delta is None:
            delta = actual - expected
        p = spec_v['provenance']
        self.check(scenario=scenario, category=category, node=node_id, prop=prop, kind='reference_disagrees',
                   expected=expected, actual=actual, delta=delta, unit=unit, tol_key=tol_key, error=abs(delta),
                   source=f'spec:{p["source"]}#{p["template"]}/{p["element"]}@{p["attribute"]}',
                   message=f'native {node_id}.{prop} is {fmt(actual)} but the source says {fmt(expected)}: '
                           f'check the reference or the spec, not the widget')


# ---- pixels (#80) -----------------------------------------------------------------------

def pixel_checks(differ: 'Differ', scenario: str, ref: Pack, cand: Pack, font_verified: bool):
    """Pixel diff of every matched still; returns the StillResults (for the contact sheet)."""
    from . import pixels  # Pillow is only needed here
    instances = list(differ.component.mapping['instances'])
    results = []
    bg = page_background(ref)
    for t_ms in pixels.unmatched_stills(ref, cand):
        differ.check(scenario=scenario, category='structure', node='page', prop='still', kind='missing_still',
                     expected=True, actual=False, delta=None, unit='none', tol_key=None, t_ms=round(t_ms, 3),
                     source='native:frames.json', message=f'the candidate has no still for the reference still at t={fmt(t_ms)}ms')
    for t_ms, ref_png, cand_png in pixels.match_stills(ref, cand):
        r = pixels.compare_still(scenario, t_ms, ref_png, cand_png, ref, cand, differ.root_part, instances, bg)
        results.append(r)
        tol = differ.tol['pixels.non_text_px']
        # Scored as a fraction of the compared area (scoring.toml span: pixel_fraction).
        area = max(1, r.compared)
        differ.result.checks.append(Check('pixels', 'pixel_fraction', r.differing / area, tol / area,
                                          r.differing <= tol + EPSILON))
        if r.differing > tol + EPSILON:
            for reg in r.regions:
                node = reg.node or 'page'
                differ.check(scenario=scenario, category='pixels', node=node, prop='pixels', kind='region',
                             expected=reg.expected, actual=reg.actual, delta=reg.pixels, unit='pixels',
                             tol_key='pixels.non_text_px', error=float(reg.pixels), t_ms=round(t_ms, 3),
                             source=f'native:{ref_png.name} (emulator still)',
                             message=f'{reg.pixels} px differ in [{reg.bbox[0]},{reg.bbox[1]},{reg.bbox[2]},{reg.bbox[3]}] '
                                     f'near {node} at t={fmt(t_ms)}ms: mostly {reg.expected} natively, {reg.actual} in Flutter')
        for node_id in r.missing_ink:
            differ.check(scenario=scenario, category='text', node=node_id, prop='ink_bounds', kind='missing_ink',
                         expected=True, actual=False, delta=None, unit='none', tol_key=None, verified=font_verified,
                         t_ms=round(t_ms, 3), source=f'native:{ref_png.name} (emulator still)',
                         message=f'{node_id} has ink natively but none in the candidate at t={fmt(t_ms)}ms')
        for node_id, ea, eb in r.ink:
            delta = max(abs(x - y) for x, y in zip(ea, eb))
            differ.check(scenario=scenario, category='text', node=node_id, prop='ink_bounds', kind='ink',
                         expected=list(ea), actual=list(eb), delta=delta, unit='px', tol_key='text.bounds_px',
                         error=float(delta), verified=font_verified, t_ms=round(t_ms, 3),
                         source=f'native:{ref_png.name} (emulator still)',
                         message=f'{node_id} ink box [l,t,r,b] expected {list(ea)} actual {list(eb)} at t={fmt(t_ms)}ms')
    return results


# ---- collapsing ------------------------------------------------------------------------

def _round(v):
    return round(v, 2) if isinstance(v, float) else (tuple(v) if isinstance(v, list) else v)


def collapse(findings: list[Finding]) -> list[Finding]:
    """One finding per root cause.

    - geometry and text bounds: same property and same delta (one offset moves
      several parts, instances and scenarios together);
    - colour, text and structure: same part, property, expected and actual;
    - motion: same part, property and kind (one per transition type; the worst
      occurrence represents it).
    Waived findings collapse only with waived ones.
    """
    groups: dict = {}
    for f in findings:
        part = f.node.split('.', 1)[-1]
        if f.category in ('geometry', 'text') and f.kind == 'value' and isinstance(f.delta, (int, float)) \
                and f.property in ('x', 'y', 'width', 'height', 'baseline', 'border_widths'):
            key = (f.category, f.kind, f.property, _round(f.delta), f.waived, f.unverified)
        elif f.category == 'motion':
            key = (f.category, f.kind, part, f.property, f.waived)
        else:
            key = (f.category, f.kind, part, f.property, _round(f.expected), _round(f.actual), f.waived, f.unverified)
        groups.setdefault(key, []).append(f)
    out = []
    for members in groups.values():
        members.sort(key=lambda f: (-f.excess, f.scenario, f.node))
        head = members[0]
        others = sorted({f'{f.scenario}:{f.node}' for f in members[1:]} - {f'{head.scenario}:{head.node}'})
        head.occurrences = len(members)
        head.also = others[:8] + ([f'... {len(others) - 8} more'] if len(others) > 8 else []) if others else None
        out.append(head)
    return out
