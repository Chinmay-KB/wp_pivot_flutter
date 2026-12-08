"""Motion comparison against a tracked reference (shell components, #129).

A tracked reference is measured from captured frames, so every row carries how
well it is known: `uncertainty_ms` (the capture interval at that sample) and
`uncertainty` (px, degrees or a plain number). This module consumes both.

Reference uncertainty is not a tolerance. The configured tolerance (`motion.px`,
`motion.duration_ms`, ...) is applied unchanged, to the error that remains once
what the capture could not resolve has been taken out, in the same way
`diff.slack_error` takes out what native timestamp slack cannot resolve. A tracked
row at (t, v) with (+-ut ms, +-uv) means the native value was somewhere in the box
[t - ut, t + ut] x [v - uv, v + uv]; the error of a candidate is the distance from
that box to the candidate's curve, and zero when the curve crosses it.

Only packs with `producer.method == "tracked"` come here (`Differ.motion` decides);
the probe path in `diff.py` is untouched. How the clock origin changes the comparison:

- `injection` (emulator, input driven): segments, tracking and delay are as for a
  probe reference. t = 0 is the host's injection time, so latency is a claim the
  reference can make.
- `pixel_onset` (passive or manual): t = 0 is the first captured frame that differs
  from rest, so the true onset lies within one capture interval before it, and
  latency means nothing. The whole series is one free-running transition. The
  candidate is aligned so its onset falls in the middle of that interval; duration
  and curve are checked, and delay and tracking never are.
"""
from __future__ import annotations

from bisect import bisect_left, bisect_right
from dataclasses import dataclass

from . import motion
from .pack import Pack


def is_tracked(ref: Pack) -> bool:
    return ref.meta['producer'].get('method') == 'tracked'


@dataclass(frozen=True)
class Sample:
    t: float
    v: float
    ut: float   # +- ms on t
    uv: float   # +- on v, in the property's unit


def samples(rows: list[dict], node: str, prop: str) -> list[Sample]:
    out = [Sample(r['t_ms'], float(r['value']), float(r['uncertainty_ms']), float(r['uncertainty']))
           for r in rows if r['node'] == node and r['property'] == prop]
    return sorted(out, key=lambda s: s.t)


class Curve:
    """A candidate series as the piecewise-linear curve the diff interpolates."""

    def __init__(self, points: list[tuple[float, float]]):
        self.points = points
        self.times = [p[0] for p in points]

    def span(self, lo: float, hi: float) -> tuple[float, float]:
        """(min, max) of the curve over [lo, hi]. A piecewise-linear curve peaks at a sample or an end."""
        vals = [motion.value_at(self.points, lo), motion.value_at(self.points, hi)]
        vals += [self.points[i][1] for i in range(bisect_left(self.times, lo), bisect_right(self.times, hi))]
        return min(vals), max(vals)


def band_error(curve: Curve, s: Sample, shift: float = 0.0) -> tuple[float, float]:
    """(error, nearest candidate value) for reference sample `s` against the candidate curve.

    The candidate time is t + shift. The error is how far the curve's range over the
    time window lies outside the value band; zero when they overlap."""
    low, high = curve.span(s.t + shift - s.ut, s.t + shift + s.ut)
    top, bottom = s.v + s.uv, s.v - s.uv
    if high < bottom:
        return bottom - high, high
    if low > top:
        return low - top, low
    return 0.0, min(max(s.v, low), high)


def worst(curve: Curve, seg: list[Sample], shift: float = 0.0):
    """(error, nearest candidate value, sample) of the sample the candidate misses by most."""
    return max(((*band_error(curve, s, shift), s) for s in seg), key=lambda e: (e[0], -e[2].t))


def _near(seg: list[Sample], t: float | None) -> Sample | None:
    return min(seg, key=lambda s: abs(s.t - t)) if seg and t is not None else None


def _source(s: Sample, unit: str, fmt) -> str:
    return f'native:motion.jsonl (tracked; reference +-{fmt(s.uv)} {unit}, +-{fmt(s.ut)} ms)'


def compare(differ, scenario: str, ref: Pack, cand: Pack):
    """The tracked counterpart of `Differ.motion`."""
    from .diff import MOTION_UNITS, segments  # diff imports this module lazily: no cycle
    origin = ref.meta['clock']['origin']
    ups = sorted(i['t_ms'] for i in ref.inputs if i['event'] in ('up', 'cancel'))
    downs = sorted(i['t_ms'] for i in ref.inputs if i['event'] == 'down')
    cand_keys = set(motion.keys(cand.motion))
    for node_id, prop in motion.keys(ref.motion):
        if (node_id, prop) not in cand_keys:
            differ.check(scenario=scenario, category='structure', node=node_id, prop=prop, expected='series',
                         actual=None, delta=None, unit='none', tol_key=None, kind='missing_series',
                         source='native:motion.jsonl (tracked)',
                         message=f'{node_id}.{prop} is animated natively but not sampled in the candidate')
            continue
        unit, tol_key = MOTION_UNITS.get(prop, ('px', 'motion.px'))
        rs = samples(ref.motion, node_id, prop)
        cpoints = motion.series(cand.motion, node_id, prop)
        if origin == 'pixel_onset':
            _free(differ, scenario, node_id, prop, None, rs, cpoints, unit, tol_key, pixel_onset=True)
            continue
        for lo, hi, t_up, driven in segments(ups, downs):
            rseg = [s for s in rs if lo <= s.t < hi]
            if not rseg:
                continue
            if driven:
                _driven(differ, scenario, node_id, prop, rseg, Curve(cpoints), unit, tol_key)
            else:
                _free(differ, scenario, node_id, prop, t_up, rseg, [p for p in cpoints if lo <= p[0] < hi],
                      unit, tol_key, pixel_onset=False)


def _driven(differ, scenario, node_id, prop, rseg, curve, unit, tol_key):
    from .diff import fmt
    err, actual, s = worst(curve, rseg)
    differ.check(scenario=scenario, category='motion', node=node_id, prop=prop, expected=round(s.v, 4),
                 actual=round(actual, 4), delta=round(actual - s.v, 4), unit=unit, tol_key=tol_key,
                 t_ms=round(s.t, 3), error=err, kind='tracking', source=_source(s, unit, fmt),
                 message=f'{node_id}.{prop} expected {fmt(s.v)} actual {fmt(actual)} at t={fmt(s.t)}ms while the '
                         f'pointer is down (reference +-{fmt(s.uv)} {unit}, +-{fmt(s.ut)} ms)')


def _free(differ, scenario, node_id, prop, t_release, rseg, cpoints, unit, tol_key, *, pixel_onset):
    from .diff import fmt
    eps = max(motion.EPS, 2 * max(s.uv for s in rseg))   # tracker noise at rest is not motion
    rpoints = [(s.t, s.v) for s in rseg]
    first = rseg[0]
    s_ref = motion.settle(rpoints, eps)
    s_cand = motion.settle(cpoints, eps) if cpoints else None
    if pixel_onset:
        # The first frame is already past the true onset, which lies up to one capture interval earlier.
        o_ref = -first.ut / 2
        o_cand = motion.onset(cpoints) if cpoints else None
        shift = (o_cand + first.ut / 2) if o_cand is not None else 0.0
        ut_onset = first.ut / 2
    else:
        o_ref = motion.onset(rpoints, eps)
        o_cand = motion.onset(cpoints, eps) if cpoints else None
        shift = (o_cand - o_ref) if (o_ref is not None and o_cand is not None) else 0.0
        ut_onset = (_near(rseg, o_ref) or first).ut
    # No candidate samples in the segment: nothing moves there.
    curve = Curve(cpoints) if cpoints else Curve([(first.t, first.v)])
    err, a_worst, s_worst = worst(curve, rseg, shift)
    t_worst, v_worst = s_worst.t, s_worst.v
    start, end = rseg[0].v, rseg[-1].v
    d_ref = (s_ref - o_ref) if (s_ref is not None and o_ref is not None) else None
    d_cand = (s_cand - o_cand) if (s_cand is not None and o_cand is not None) else None
    candidates = []
    if d_ref is not None and d_cand is not None:
        u_d = ut_onset + (_near(rseg, s_ref) or first).ut
        dd = d_cand - d_ref
        candidates.append(('duration', dict(
            prop=prop, expected=round(d_ref, 3), actual=round(d_cand, 3), delta=round(dd, 3), unit='ms',
            tol_key='motion.duration_ms', hint=f'native transition takes {fmt(d_ref)} ms', t_ms=round(o_ref, 3),
            error=max(0.0, abs(dd) - u_d), source=f'native:motion.jsonl (tracked; reference +-{fmt(u_d)} ms)',
            message=f'{node_id}.{prop} transition takes {fmt(d_cand)} ms, native {fmt(d_ref)} ms '
                    f'(reference +-{fmt(u_d)} ms)')))
    if not pixel_onset and o_ref is not None and o_cand is not None:
        # Latency is only a claim when t = 0 is the host's injection time.
        lat_ref, lat_cand = o_ref - t_release, o_cand - t_release
        dl = lat_cand - lat_ref
        candidates.append(('delay', dict(
            prop=prop, expected=round(lat_ref, 3), actual=round(lat_cand, 3), delta=round(dl, 3), unit='ms',
            tol_key='motion.delay_ms', t_ms=round(o_ref, 3), error=max(0.0, abs(dl) - ut_onset),
            source=f'native:motion.jsonl (tracked; reference +-{fmt(ut_onset)} ms)',
            message=f'{node_id}.{prop} starts {fmt(lat_cand)} ms after release, native {fmt(lat_ref)} ms '
                    f'(reference +-{fmt(ut_onset)} ms)')))
    value = dict(prop=prop, expected=round(v_worst, 4), actual=round(a_worst, 4), delta=round(a_worst - v_worst, 4),
                 unit=unit, tol_key=tol_key, t_ms=round(t_worst, 3), error=err, source=_source(s_worst, unit, fmt))
    if pixel_onset and o_cand is None:
        value['message'] = (f'{node_id}.{prop}: native moves but the candidate never does (expected {fmt(v_worst)} '
                            f'actual {fmt(a_worst)} at t={fmt(t_worst)}ms)')
    elif (o_ref is None) != (o_cand is None):
        moving = 'native' if o_ref is not None else 'candidate'
        value['message'] = (f'{node_id}.{prop}: only the {moving} side moves after release (expected {fmt(v_worst)} '
                            f'actual {fmt(a_worst)} at t={fmt(t_worst)}ms)')
    else:
        value['hint'] = differ._easing_hint(cpoints, o_cand, d_cand, start, end, None) if o_cand is not None else None
        value['message'] = (f'{node_id}.{prop} expected {fmt(v_worst)} actual {fmt(a_worst)} at t={fmt(t_worst)}ms '
                            f'(onsets aligned; reference +-{fmt(s_worst.uv)} {unit}, +-{fmt(s_worst.ut)} ms)')
    candidates.append(('value', value))
    emitted = False
    for kind, args in candidates:
        mark = len(differ.result.findings)
        differ.check(scenario=scenario, category='motion', node=node_id, kind=kind, **args)
        if len(differ.result.findings) > mark:
            if emitted:
                differ.result.findings.pop()   # one finding per transition: keep the most explanatory
            emitted = True
