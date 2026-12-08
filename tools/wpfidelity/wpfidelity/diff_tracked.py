"""Motion comparison against a tracked reference (shell components, #129).

A tracked reference is measured from captured frames, so every row carries how
well it is known: `uncertainty_ms` (the capture interval at that sample) and
`uncertainty` (px, degrees or a plain number).

Reference uncertainty never changes a pass threshold. Errors are the raw distance
between the reference value and the candidate (the curve at t + shift, with the same
+-1 ms timestamp slack as `diff.slack_error`), compared with the configured
tolerance. What uncertainty decides is whether a comparison can be trusted:

- a value check is *verified* only when the row's `uncertainty` is within the
  tolerance for that property;
- a duration or delay check is *verified* only when the capture interval is at most
  `MAX_TIMING_INTERVAL_MS` (25 ms, i.e. 40 fps or better; plan, Evidence rules);
- an unverified comparison is reported as an `unverified` finding (never failing,
  never recorded as a check, so it can neither pass nor feed the score), with the
  uncertainty in its message;
- a series whose noise floor (2 x uncertainty) is a sizeable fraction of its own
  amplitude cannot be resolved: it gets an unverified `reference_unresolved`
  finding instead of being compared.

Only packs with `producer.method == "tracked"` come here (`Differ.motion` decides);
the probe path in `diff.py` is untouched. How the clock origin changes the comparison:

- `injection` (emulator, input driven): segments, tracking and delay are as for a
  probe reference. t = 0 is the host's injection time, so latency is a claim the
  reference can make.
- `pixel_onset` (passive or manual): t = 0 is the first captured frame that differs
  from rest, so the true onset lies within one capture interval before it, and
  latency means nothing. The whole series is one free-running transition. The
  candidate is aligned by one clock offset, searched within half that interval
  around the nominal onset (one offset for the whole series, not a window per
  sample); duration and curve are checked, and delay and tracking never are.

Onset and settle are estimators, so both sides use the same one: the reference's noise
floor (`eps`) for settle, and for onset of an injection transition. (An exact candidate
settled with a tighter threshold would read slower than an identical reference.) The
noise floor can no longer hide a transition: past `UNRESOLVED_FRACTION` of the amplitude
the series is reported as `reference_unresolved`. A pixel_onset candidate's onset is its
true start (`motion.EPS`), the reference's being half an interval before its first frame.
"""
from __future__ import annotations

from dataclasses import dataclass

from . import motion
from .findings import Finding
from .pack import Pack

MAX_TIMING_INTERVAL_MS = 25.0
UNRESOLVED_FRACTION = 0.25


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


def _fn(points):
    return lambda x: motion.value_at(points, x)


def worst(f, seg, shift=0.0):
    """(error, candidate value, sample) of the sample the candidate misses by most (raw, +-1 ms slack)."""
    from .diff import slack_error
    out = []
    for s in seg:
        err, actual = slack_error(lambda x, s=s: f(x + shift), s.t, s.v)
        out.append((err, actual, s))
    return max(out, key=lambda e: (e[0], -e[2].t))


def _median_step(seg):
    gaps = sorted(b.t - a.t for a, b in zip(seg, seg[1:]))
    return gaps[len(gaps) // 2] if gaps else 0.0


def _near(seg, t):
    return min(seg, key=lambda s: abs(s.t - t)) if seg and t is not None else None


def _source(s, unit, fmt):
    return f'native:motion.jsonl (tracked; reference +-{fmt(s.uv)} {unit}, +-{fmt(s.ut)} ms)'


def compare(differ, scenario, ref, cand):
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
                _driven(differ, scenario, node_id, prop, rseg, cpoints, unit, tol_key)
            else:
                _free(differ, scenario, node_id, prop, t_up, rseg, [p for p in cpoints if lo <= p[0] < hi],
                      unit, tol_key, pixel_onset=False)


def _unverified(differ, scenario, node_id, kind, why, **a):
    """An unverified finding: reported, never failing, and not recorded as a check."""
    return Finding(component=differ.component.id, scenario=scenario, category='motion', node=node_id,
                   property=a['prop'], expected=a['expected'], actual=a['actual'], delta=a['delta'], unit=a['unit'],
                   tolerance=differ.tol[a['tol_key']], source=a['source'], message=f"UNVERIFIED ({why}): {a['message']}",
                   t_ms=a.get('t_ms'), kind=kind, target=differ.target, hint=a.get('hint'), unverified=True)


def _driven(differ, scenario, node_id, prop, rseg, cpoints, unit, tol_key):
    from .diff import fmt
    err, actual, s = worst(_fn(cpoints), rseg)
    args = dict(prop=prop, expected=round(s.v, 4), actual=round(actual, 4), delta=round(actual - s.v, 4), unit=unit,
                tol_key=tol_key, t_ms=round(s.t, 3), source=_source(s, unit, fmt),
                message=f'{node_id}.{prop} expected {fmt(s.v)} actual {fmt(actual)} at t={fmt(s.t)}ms while the '
                        f'pointer is down (reference +-{fmt(s.uv)} {unit}, +-{fmt(s.ut)} ms)')
    uv, tol = max(x.uv for x in rseg), differ.tol[tol_key]
    if uv > tol:
        differ.result.findings.append(_unverified(
            differ, scenario, node_id, 'tracking',
            f'reference +-{fmt(uv)} {unit} exceeds the {fmt(tol)} {unit} tolerance', **args))
        return
    differ.check(scenario=scenario, category='motion', node=node_id, kind='tracking', error=err, **args)


def _free(differ, scenario, node_id, prop, t_release, rseg, cpoints, unit, tol_key, *, pixel_onset):
    from .diff import fmt
    first = rseg[0]
    values = [s.v for s in rseg]
    amplitude = max(values) - min(values)
    eps = max(motion.EPS, 2 * max(s.uv for s in rseg))   # the reference's noise floor at rest
    if amplitude > 1e-9 and eps >= UNRESOLVED_FRACTION * amplitude:
        differ.result.findings.append(Finding(
            component=differ.component.id, scenario=scenario, category='motion', node=node_id, property=prop,
            expected=round(amplitude, 4), actual=None, delta=None, unit=unit, tolerance=None,
            source=_source(max(rseg, key=lambda s: s.uv), unit, fmt), kind='reference_unresolved',
            target=differ.target, unverified=True,
            message=f'UNVERIFIED: {node_id}.{prop} moves {fmt(amplitude)} {unit} natively but the reference is only '
                    f'known to +-{fmt(max(s.uv for s in rseg))} {unit}: the transition cannot be resolved, so it was '
                    f'not compared'))
        return
    rpoints = [(s.t, s.v) for s in rseg]
    f = _fn(cpoints) if cpoints else (lambda x: first.v)
    s_ref = motion.settle(rpoints, eps)
    interval = max(s.ut for s in rseg)

    step = _median_step(rseg)
    last = max([s.t for s in rseg] + [p[0] for p in cpoints])

    def decimated(at):
        """The candidate read at the reference's own sample times (and on at the same spacing past the
        reference's end, so a late candidate is still seen): the same estimator on the same grid."""
        times = [s.t for s in rseg]
        while step and times[-1] + step <= last - at:
            times.append(times[-1] + step)
        return [(t, f(t + at)) for t in times]

    if pixel_onset:
        o_ref = -first.ut / 2   # the first changed frame is past the true onset, up to one interval earlier
        o_true = motion.onset(cpoints) if cpoints else None
        nominal = (o_true + first.ut / 2) if o_true is not None else 0.0
        half = int(first.ut / 2)
        shifts = [nominal + k for k in range(-half, half + 1)]
        shift = min(shifts, key=lambda x: (worst(f, rseg, x)[0], abs(x - nominal)))
        o_cand = o_true
        s_cand = motion.settle(decimated(shift), eps) if cpoints else None
        o_cand_ref = (o_true - shift) if o_true is not None else None   # on the reference's clock
        ut_onset = first.ut / 2
    else:
        o_ref = motion.onset(rpoints, eps)
        dec = decimated(0.0) if cpoints else []
        o_cand = motion.onset(dec, eps) if dec else None
        s_cand = motion.settle(dec, eps) if dec else None
        o_cand_ref = o_cand
        shift = (o_cand - o_ref) if (o_ref is not None and o_cand is not None) else 0.0
        ut_onset = (_near(rseg, o_ref) or first).ut
    err, a_worst, s_worst = worst(f, rseg, shift)
    t_worst, v_worst = s_worst.t, s_worst.v
    start, end = rseg[0].v, rseg[-1].v
    d_ref = (s_ref - o_ref) if (s_ref is not None and o_ref is not None) else None
    d_cand = (s_cand - o_cand_ref) if (s_cand is not None and o_cand_ref is not None) else None
    timing_why = None if interval <= MAX_TIMING_INTERVAL_MS else (
        f'capture interval {fmt(interval)} ms exceeds {fmt(MAX_TIMING_INTERVAL_MS)} ms: timing needs 40 fps or better')
    candidates = []   # (kind, args, reason it is unverified or None)
    if d_ref is not None and d_cand is not None:
        u_d = ut_onset + (_near(rseg, s_ref) or first).ut
        dd = d_cand - d_ref
        candidates.append(('duration', dict(
            prop=prop, expected=round(d_ref, 3), actual=round(d_cand, 3), delta=round(dd, 3), unit='ms',
            tol_key='motion.duration_ms', hint=f'native transition takes {fmt(d_ref)} ms', t_ms=round(o_ref, 3),
            error=abs(dd), source=f'native:motion.jsonl (tracked; reference +-{fmt(u_d)} ms)',
            message=f'{node_id}.{prop} transition takes {fmt(d_cand)} ms, native {fmt(d_ref)} ms '
                    f'(reference +-{fmt(u_d)} ms)'), timing_why))
    if not pixel_onset and o_ref is not None and o_cand is not None:
        lat_ref, lat_cand = o_ref - t_release, o_cand - t_release
        dl = lat_cand - lat_ref
        candidates.append(('delay', dict(
            prop=prop, expected=round(lat_ref, 3), actual=round(lat_cand, 3), delta=round(dl, 3), unit='ms',
            tol_key='motion.delay_ms', t_ms=round(o_ref, 3), error=abs(dl),
            source=f'native:motion.jsonl (tracked; reference +-{fmt(ut_onset)} ms)',
            message=f'{node_id}.{prop} starts {fmt(lat_cand)} ms after release, native {fmt(lat_ref)} ms '
                    f'(reference +-{fmt(ut_onset)} ms)'), timing_why))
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
                            f'(onsets aligned, candidate read within +-1 ms; reference +-{fmt(s_worst.uv)} {unit}, '
                            f'+-{fmt(s_worst.ut)} ms)')
    uv, tol = max(s.uv for s in rseg), differ.tol[tol_key]
    candidates.append(('value', value, None if uv <= tol else
                       f'reference +-{fmt(uv)} {unit} exceeds the {fmt(tol)} {unit} tolerance'))
    emitted, held = False, []
    for kind, args, why in candidates:
        if why:
            held.append(_unverified(differ, scenario, node_id, kind, why, **args))
            continue
        mark = len(differ.result.findings)
        differ.check(scenario=scenario, category='motion', node=node_id, kind=kind, **args)
        if len(differ.result.findings) > mark:
            if emitted:
                differ.result.findings.pop()   # one finding per transition: keep the most explanatory
            emitted = True
    differ.result.findings.extend(held)   # unverified findings never fail: always show them
