"""Fidelity score (#89): one deterministic number per component and package.

Definition (version in scoring.toml; any change bumps it):

- Every check from the structured diff, the pixel diff and the motion
  comparison scores 1 within tolerance, falling linearly to 0 at tolerance
  plus a fixed span for its unit.
- A missing node or series fails its structure check and scores 0 there.
- Checks group into categories with fixed weights. A category scores the mean
  of its checks; a component scores the weighted mean of its categories x 100.
- A component reports 100 only if every check is within tolerance; otherwise
  it is capped at 99.9. Waived findings still lose their points: a waiver
  changes pass or fail, not the score.
- Typography is scored only when the candidate used Segoe WP. With the
  fallback font it is `unverified` and excluded, and the output says so.
- Checks of the reference against the source spec (`reference_disagrees`)
  measure the reference, not the widget, and are not scored.
- The package score is the mean over all components; a component without a
  reference pack counts as 0 and is listed.

The same inputs always give the same score: checks are summed in a fixed
order and the result is rounded to 0.01.
"""
from __future__ import annotations

import math
import tomllib
from pathlib import Path

from .config import TOOL_DIR
from .tolerances import EPSILON

SCORING_FILE = TOOL_DIR / 'scoring.toml'
CAP = 99.9


def load(path: Path = SCORING_FILE) -> dict:
    return tomllib.loads(path.read_text(encoding='utf-8'))


def check_value(check, spans: dict) -> float:
    """Score of one check in [0, 1]."""
    if check.error is None:
        return 1.0 if check.passed else 0.0
    tol = check.tolerance or 0.0
    excess = check.error - tol
    if excess <= EPSILON:
        return 1.0
    span = spans.get(check.unit, spans['none'])
    return max(0.0, 1.0 - excess / span)


def score_checks(checks: list, verified_typography: bool, config: dict | None = None) -> dict:
    """Category and component score for one component (and target)."""
    config = config or load()
    weights, spans, category_of = config['weights'], config['spans'], config['categories']
    groups = {c: [] for c in weights}
    all_within = True
    for check in checks:
        if check.kind == 'reference_disagrees':
            continue
        category = category_of[check.category]
        if category == 'typography' and not verified_typography:
            continue
        value = check_value(check, spans)
        groups[category].append(value)
        all_within &= value >= 1.0 - 1e-12 and check.passed
    categories = {}
    total_weight = weighted = 0.0
    for name, weight in weights.items():
        values = groups[name]
        if name == 'typography' and not verified_typography:
            categories[name] = {'status': 'unverified', 'weight': weight,
                                'reason': 'candidate rendered without Segoe WP; typography excluded'}
            continue
        if not values:
            categories[name] = {'status': 'no_checks', 'weight': weight}
            continue
        mean = math.fsum(sorted(values)) / len(values)
        categories[name] = {'score': round(mean, 6), 'checks': len(values),
                            'failing': sum(1 for v in values if v < 1.0), 'weight': weight}
        total_weight += weight
        weighted += weight * mean
    raw = 100.0 * weighted / total_weight if total_weight else 0.0
    score = 100.0 if all_within and total_weight else min(CAP, raw)
    return {'score': round(score, 2), 'raw': round(raw, 4), 'categories': categories,
            'all_within_tolerance': all_within, 'verified_typography': verified_typography}


def package_score(component_scores: dict[str, float | None]) -> tuple[float, list[str]]:
    """Mean over components; None (uncaptured or unrendered) counts as 0 and is listed."""
    missing = sorted(c for c, s in component_scores.items() if s is None)
    values = [s or 0.0 for _, s in sorted(component_scores.items())]
    return (round(math.fsum(values) / len(values), 2) if values else 0.0), missing


def describe(config: dict | None = None) -> dict:
    config = config or load()
    return {'score_version': config['score_version'], 'weights': config['weights'], 'spans': config['spans']}
