"""The finding record every comparison emits (CONTRACT.md, "Findings")."""
from __future__ import annotations

from dataclasses import dataclass, asdict

# Ranking order from #79: structure, then geometry, then motion, colour, text.
CATEGORIES = ('structure', 'geometry', 'motion', 'colour', 'text', 'pixels')
DEFAULT_MAX_FINDINGS = 10


@dataclass
class Finding:
    component: str
    scenario: str
    category: str
    node: str
    property: str
    expected: object
    actual: object
    delta: float | None
    unit: str
    tolerance: float | None
    source: str
    message: str
    t_ms: float | None = None
    kind: str = 'value'
    target: str = 'tester'
    waived: bool = False
    waiver_reason: str | None = None
    hint: str | None = None
    id: str = ''

    def __post_init__(self):
        if self.category not in CATEGORIES:
            raise ValueError(f'unknown category {self.category}')
        if not self.id:
            suffix = '' if self.kind == 'value' else f'#{self.kind}'
            self.id = f'{self.component}/{self.scenario}/{self.node}/{self.property}{suffix}'

    @property
    def excess(self) -> float:
        """How far past tolerance, relative to the tolerance (structure ranks first)."""
        if self.delta is None or self.tolerance is None:
            return float('inf')
        over = abs(self.delta) - self.tolerance
        return over / self.tolerance if self.tolerance > 0 else over * 1e6

    def to_json(self) -> dict:
        out = asdict(self)
        out['severity'] = CATEGORIES.index(self.category)
        if self.t_ms is None:
            out.pop('t_ms')
        for key in ('waiver_reason', 'hint'):
            if out[key] is None:
                out.pop(key)
        return out


def rank(findings: list[Finding]) -> list[Finding]:
    """Deterministic order: unwaived first, then category, then excess, then id."""
    return sorted(findings, key=lambda f: (f.waived, CATEGORIES.index(f.category), -f.excess, f.id))


def summarize(findings: list[Finding], max_findings: int = DEFAULT_MAX_FINDINGS) -> dict:
    ranked = rank(findings)
    active = [f for f in ranked if not f.waived]
    counts = {c: sum(1 for f in active if f.category == c) for c in CATEGORIES}
    return {
        'counts': {'total': len(active), 'waived': len(ranked) - len(active), 'by_category': counts},
        'findings': [f.to_json() for f in ranked[:max_findings]],
        'truncated': len(ranked) > max_findings,
    }
