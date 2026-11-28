"""Silverlight / WPF easing functions, ported exactly.

Each function maps normalised time t in [0, 1] to progress. EaseIn is the
core curve; EaseOut and EaseInOut derive from it exactly as
EasingFunctionBase does. Silverlight's default EasingMode is EaseOut.

The Dart port in lib/src/silverlight_easing.dart must agree to 1e-9 on the
shared vectors in tools/wpfidelity/easing_vectors.json (see
tests/test_easing.py and test/silverlight_easing_test.dart).
"""
from __future__ import annotations

import math

DEFAULTS = {
    'ExponentialEase': {'Exponent': 2.0},
    'PowerEase': {'Power': 2.0},
    'BackEase': {'Amplitude': 1.0},
    'ElasticEase': {'Oscillations': 3, 'Springiness': 3.0},
    'BounceEase': {'Bounces': 3, 'Bounciness': 2.0},
}
MODES = ('EaseIn', 'EaseOut', 'EaseInOut')


def _is_zero(x: float) -> bool:
    return abs(x) < 2.2204460492503131e-15  # WPF DoubleUtil.IsZero (10 * DBL_EPSILON)


def _ease_in(kind: str, t: float, p: dict) -> float:
    if kind == 'ExponentialEase':
        factor = p['Exponent']
        return t if _is_zero(factor) else (math.exp(factor * t) - 1.0) / (math.exp(factor) - 1.0)
    if kind == 'PowerEase':
        return math.pow(t, max(0.0, p['Power']))
    if kind == 'QuadraticEase':
        return t * t
    if kind == 'CubicEase':
        return t * t * t
    if kind == 'QuarticEase':
        return t * t * t * t
    if kind == 'QuinticEase':
        return t * t * t * t * t
    if kind == 'SineEase':
        return 1.0 - math.sin(math.pi * 0.5 * (1.0 - t))
    if kind == 'CircleEase':
        t = max(0.0, min(1.0, t))
        return 1.0 - math.sqrt(1.0 - t * t)
    if kind == 'BackEase':
        amplitude = max(0.0, p['Amplitude'])
        return t * t * t - t * amplitude * math.sin(math.pi * t)
    if kind == 'ElasticEase':
        oscillations = max(0.0, float(p['Oscillations']))
        springiness = max(0.0, p['Springiness'])
        expo = t if _is_zero(springiness) else (math.exp(springiness * t) - 1.0) / (math.exp(springiness) - 1.0)
        return expo * math.sin((2.0 * math.pi * oscillations + math.pi * 0.5) * t)
    if kind == 'BounceEase':
        bounces = max(0.0, float(p['Bounces']))
        bounciness = p['Bounciness']
        if bounciness < 1.0 or abs(bounciness - 1.0) < 2.2204460492503131e-15:
            bounciness = 1.001
        power = math.pow(bounciness, bounces)
        one_minus = 1.0 - bounciness
        sum_of_units = (1.0 - power) / one_minus + power * 0.5
        unit_at_t = t * sum_of_units
        bounce_at_t = math.log(-unit_at_t * (1.0 - bounciness) + 1.0, bounciness)
        start = math.floor(bounce_at_t)
        end = start + 1.0
        start_time = (1.0 - math.pow(bounciness, start)) / (one_minus * sum_of_units)
        end_time = (1.0 - math.pow(bounciness, end)) / (one_minus * sum_of_units)
        mid_time = (start_time + end_time) * 0.5
        relative = t - mid_time
        radius = mid_time - start_time
        amplitude = math.pow(1.0 / bounciness, bounces - start)
        return (-amplitude / (radius * radius)) * (relative - radius) * (relative + radius)
    raise ValueError(f'unknown easing {kind}')


def ease(kind: str | None, t: float, mode: str = 'EaseOut', **params) -> float:
    """Progress for normalised time t. kind None means linear (no easing)."""
    if kind is None:
        return t
    if mode not in MODES:
        raise ValueError(f'unknown EasingMode {mode}')
    p = dict(DEFAULTS.get(kind, {}))
    p.update(params)
    if mode == 'EaseIn':
        return _ease_in(kind, t, p)
    if mode == 'EaseOut':
        return 1.0 - _ease_in(kind, 1.0 - t, p)
    if t < 0.5:
        return _ease_in(kind, t * 2.0, p) * 0.5
    return (1.0 - _ease_in(kind, (1.0 - t) * 2.0, p)) * 0.5 + 0.5


def from_spec(easing: dict | None):
    """Callable t -> progress for a spec.json easing object ({type, mode, ...params}) or None."""
    if easing is None:
        return lambda t: t
    params = {k: v for k, v in easing.items() if k not in ('type', 'mode')}
    return lambda t: ease(easing['type'], t, easing.get('mode', 'EaseOut'), **params)


def vectors() -> list[dict]:
    """The shared test vectors: every easing and mode at fixed times."""
    cases = [
        ('ExponentialEase', {'Exponent': 15.0}), ('ExponentialEase', {'Exponent': 2.0}), ('ExponentialEase', {'Exponent': 0.0}),
        ('PowerEase', {'Power': 2.5}), ('QuadraticEase', {}), ('CubicEase', {}), ('QuarticEase', {}), ('QuinticEase', {}),
        ('SineEase', {}), ('CircleEase', {}), ('BackEase', {'Amplitude': 0.3}), ('BackEase', {'Amplitude': 1.0}),
        ('ElasticEase', {'Oscillations': 3, 'Springiness': 3.0}), ('ElasticEase', {'Oscillations': 1, 'Springiness': 0.0}),
        ('BounceEase', {'Bounces': 3, 'Bounciness': 2.0}), ('BounceEase', {'Bounces': 2, 'Bounciness': 0.5}),
    ]
    times = [0.0, 0.05, 0.1, 0.25, 1 / 3, 0.5, 0.6, 0.75, 0.9, 0.99, 1.0]
    out = []
    for kind, params in cases:
        for mode in MODES:
            out.append({'type': kind, 'mode': mode, 'params': params,
                        'points': [[t, ease(kind, t, mode, **params)] for t in times]})
    return out
