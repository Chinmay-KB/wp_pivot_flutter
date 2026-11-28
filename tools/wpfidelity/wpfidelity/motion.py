"""Motion series helpers shared by capture (repeat check) and diff.

Native motion starts on the first rendering tick after the triggering input,
so its onset jitters by up to one frame between runs. Pointwise comparison at
equal timestamps would turn that jitter into tens of pixels on a fast ramp.
Comparisons therefore align onsets, report the onset (start delay) difference
separately, and compare the aligned curves pointwise.
"""
from __future__ import annotations

from bisect import bisect_left
from dataclasses import dataclass

EPS = 0.01  # a series has "started moving" once it departs this far from its first value


def series(rows: list[dict], node: str, prop: str) -> list[tuple[float, float]]:
    out = [(r['t_ms'], float(r['value'])) for r in rows if r['node'] == node and r['property'] == prop]
    out.sort()
    return out


def keys(rows: list[dict]) -> list[tuple[str, str]]:
    return sorted({(r['node'], r['property']) for r in rows if not isinstance(r['value'], str)})


def value_at(s: list[tuple[float, float]], t: float) -> float:
    """Linear interpolation, clamped to the ends."""
    if not s:
        raise ValueError('empty series')
    times = [p[0] for p in s]
    i = bisect_left(times, t)
    if i == 0:
        return s[0][1]
    if i >= len(s):
        return s[-1][1]
    (t0, v0), (t1, v1) = s[i - 1], s[i]
    if t1 == t0:
        return v1
    return v0 + (v1 - v0) * (t - t0) / (t1 - t0)


def bracket(s: list[tuple[float, float]], t: float) -> tuple[float, float]:
    """(low, high) values the series can take at t, given only its samples.

    Between two samples the curve is unknown; for monotonic motion it lies
    between the bracketing sample values. At an exact sample time the bracket
    is that value.
    """
    times = [p[0] for p in s]
    i = bisect_left(times, t)
    if i < len(s) and s[i][0] == t:
        return s[i][1], s[i][1]
    if i == 0:
        return s[0][1], s[0][1]
    if i >= len(s):
        return s[-1][1], s[-1][1]
    a, b = s[i - 1][1], s[i][1]
    return min(a, b), max(a, b)


def onset(s: list[tuple[float, float]], eps: float = EPS) -> float | None:
    """Time of the last sample still at rest before the first departure, interpolated to where motion begins.

    Uses the sample before the first departure so a curve sampled every
    frame and the same curve sampled every millisecond give the same onset
    to within a frame-independent bound: the onset is extrapolated back from
    the first two moving samples when they exist.
    """
    if not s:
        return None
    v0 = s[0][1]
    for i, (t, v) in enumerate(s):
        if abs(v - v0) > eps:
            if i == 0:
                return t
            t_prev = s[i - 1][0]
            # Extrapolate the first moving segment back to the rest value.
            if i + 1 < len(s) and abs(s[i + 1][1] - v) > 1e-9:
                t1, v1 = s[i + 1]
                slope = (v1 - v) / (t1 - t)
                guess = t - (v - v0) / slope
                return max(t_prev, min(t, guess))
            return t_prev
    return None


def settle(s: list[tuple[float, float]], eps: float = EPS) -> float | None:
    """First time after which the series stays within eps of its final value."""
    if not s:
        return None
    final = s[-1][1]
    last_away = None
    for t, v in s:
        if abs(v - final) > eps:
            last_away = t
    if last_away is None:
        return None
    later = [t for t, _ in s if t > last_away]
    if not later:
        return None
    # Extrapolate the last moving segment forward to the final value, so a
    # curve sampled every frame and the same curve sampled every millisecond
    # settle at the same time (mirror of `onset`).
    i = next(k for k, (t, _) in enumerate(s) if t == last_away)
    if i > 0 and abs(s[i][1] - s[i - 1][1]) > 1e-9:
        (t0, v0), (t1, v1) = s[i - 1], s[i]
        slope = (v1 - v0) / (t1 - t0)
        guess = t1 + (final - v1) / slope
        return max(t1, min(later[0], guess))
    return later[0]


@dataclass
class Comparison:
    max_abs: float
    mean_abs: float
    worst_t: float | None
    expected_at_worst: float | None
    actual_at_worst: float | None
    onset_ref: float | None
    onset_cand: float | None
    delay: float           # candidate onset minus reference onset (0 if either never moves)
    duration_ref: float | None
    duration_cand: float | None
    samples: int


def compare(ref: list[tuple[float, float]], cand: list[tuple[float, float]], align: bool = True) -> Comparison:
    """Compare a candidate series to the reference at every reference sample time.

    The error at a reference sample is its distance outside the candidate's
    bracket at the aligned time (see `bracket`): disagreement that sampling
    alone cannot explain. With a densely sampled candidate (Flutter is
    sampled every millisecond during motion) the bracket is tight and this is
    the pointwise error.
    """
    o_ref, o_cand = onset(ref), onset(cand)
    delay = (o_cand - o_ref) if (align and o_ref is not None and o_cand is not None) else 0.0
    errors = []
    for t, v in ref:
        low, high = bracket(cand, t + delay)
        nearest = min(max(v, low), high)
        errors.append((abs(nearest - v), t, v, value_at(cand, t + delay) if low != high else low))
    worst = max(errors, default=(0.0, None, None, None))
    s_ref, s_cand = settle(ref), settle(cand)
    return Comparison(
        max_abs=worst[0], mean_abs=sum(e[0] for e in errors) / len(errors) if errors else 0.0,
        worst_t=worst[1], expected_at_worst=worst[2], actual_at_worst=worst[3],
        onset_ref=o_ref, onset_cand=o_cand, delay=delay,
        duration_ref=(s_ref - o_ref) if (s_ref is not None and o_ref is not None) else None,
        duration_cand=(s_cand - o_cand) if (s_cand is not None and o_cand is not None) else None,
        samples=len(errors))
