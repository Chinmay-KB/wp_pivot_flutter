"""Tolerance and waiver configuration (CONTRACT.md, "Tolerances").

Defaults live in `wpfidelity.toml` under `[tolerances]`. A component may
override them in `components/<component>/tolerances.toml`. An override that is
*looser* than the default must carry a written reason in `[reasons]`, so a
tolerance can never be weakened silently. Waivers excuse one specific finding
and never change the default.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from fnmatch import fnmatchcase
from pathlib import Path
import tomllib

from .errors import ToolError

# Every tolerance key the tool understands, with its unit. Values are the
# absolute error allowed: a check passes when |actual - expected| <= value.
KEYS = {
    'geometry.edge_px': 'px',          # each edge of a non-text node's bounds
    'geometry.opacity': 'opacity',     # resting opacity, 0..1
    'colour.channel': 'levels',        # per sRGB 8-bit channel
    'text.bounds_px': 'px',            # each edge of text ink/line bounds
    'text.baseline_px': 'px',          # first baseline
    'text.size_px': 'px',              # font size
    'text.weight': 'weight',           # font weight (100..900)
    'motion.px': 'px',                 # animated position or size, every sample
    'motion.opacity': 'opacity',       # animated opacity, every sample
    'motion.scale': 'scale',           # animated scale factor, every sample
    'motion.deg': 'deg',               # animated rotation, every sample
    'motion.duration_ms': 'ms',        # transition duration
    'motion.delay_ms': 'ms',           # transition start delay
    'pixels.non_text_px': 'pixels',    # differing pixels outside text masks
}

# Tracking issue #68 values. Frozen by #72; changing them is a reviewed change.
DEFAULTS = {
    'geometry.edge_px': 0.0,
    'geometry.opacity': 0.0,
    'colour.channel': 0,
    'text.bounds_px': 1.0,
    'text.baseline_px': 1.0,
    'text.size_px': 0.0,
    'text.weight': 0,
    'motion.px': 1.0,
    'motion.opacity': 1 / 255,
    'motion.scale': 0.002,
    'motion.deg': 0.5,
    'motion.duration_ms': 1000 / 60,
    'motion.delay_ms': 1000 / 60,
    'pixels.non_text_px': 0,
}

# Floating-point slack added to every comparison so that 0-tolerance checks are
# not failed by representation noise (for example 69.00000000001 vs 69).
EPSILON = 1e-6


def _flatten(table: dict, prefix: str = '') -> dict:
    out = {}
    for key, value in table.items():
        name = f'{prefix}{key}'
        if isinstance(value, dict):
            out.update(_flatten(value, name + '.'))
        else:
            out[name] = value
    return out


@dataclass
class Waiver:
    node: str
    property: str
    reason: str
    scenario: str = '*'
    max_delta: float | None = None
    issue: str | None = None
    target: str = '*'   # render target glob (tester, chrome): scope engine-specific waivers

    def matches(self, scenario: str, node: str, prop: str, delta: float | None, target: str = 'tester') -> bool:
        if not (fnmatchcase(scenario, self.scenario) and fnmatchcase(node, self.node) and fnmatchcase(prop, self.property)
                and fnmatchcase(target, self.target)):
            return False
        if self.max_delta is not None and (delta is None or abs(delta) > self.max_delta + EPSILON):
            return False
        return True


@dataclass
class Tolerances:
    values: dict
    waivers: list = field(default_factory=list)
    reasons: dict = field(default_factory=dict)
    source: str = 'defaults'

    def __getitem__(self, key: str) -> float:
        if key not in KEYS:
            raise KeyError(key)
        return self.values[key]

    def within(self, key: str, delta: float) -> bool:
        return abs(delta) <= self[key] + EPSILON

    def waiver_for(self, scenario: str, node: str, prop: str, delta: float | None, target: str = 'tester'):
        return next((w for w in self.waivers if w.matches(scenario, node, prop, delta, target)), None)

    def to_json(self) -> dict:
        return {
            'source': self.source,
            'values': dict(sorted(self.values.items())),
            'reasons': self.reasons,
            'waivers': [w.__dict__ for w in self.waivers],
        }


def parse(text: str, defaults: dict | None = None, source: str = '<string>') -> Tolerances:
    """Parse a component tolerance file against the defaults."""
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as exc:
        raise ToolError('tolerances_invalid', f'{source}: {exc}', path=source) from exc
    base = dict(DEFAULTS)
    base.update(_flatten(defaults or {}))
    unknown = set(base) - set(KEYS)
    if unknown:
        raise ToolError('tolerances_invalid', f'Unknown default tolerance keys: {sorted(unknown)}', path=source)
    if data.get('schema_version', 1) != 1:
        raise ToolError('tolerances_invalid', f'{source}: unsupported schema_version', path=source)
    overrides = _flatten(data.get('tolerances', {}))
    reasons = _flatten(data.get('reasons', {}))
    values = dict(base)
    for key, value in overrides.items():
        if key not in KEYS:
            raise ToolError('tolerances_invalid', f'{source}: unknown tolerance {key!r}', path=source, known=sorted(KEYS))
        if isinstance(value, bool) or not isinstance(value, (int, float)) or value < 0:
            raise ToolError('tolerances_invalid', f'{source}: {key} must be a non-negative number', path=source)
        if value > base[key] + EPSILON and not str(reasons.get(key, '')).strip():
            raise ToolError('tolerance_weakened',
                            f'{source}: {key}={value} is looser than the default {base[key]} and has no entry in [reasons].',
                            path=source, key=key)
        values[key] = value
    waivers = []
    for index, raw in enumerate(data.get('waivers', [])):
        missing = [k for k in ('node', 'property', 'reason') if not str(raw.get(k, '')).strip()]
        if missing:
            raise ToolError('tolerances_invalid', f'{source}: waiver {index} is missing {missing}', path=source)
        extra = set(raw) - {'node', 'property', 'reason', 'scenario', 'max_delta', 'issue', 'target'}
        if extra:
            raise ToolError('tolerances_invalid', f'{source}: waiver {index} has unknown keys {sorted(extra)}', path=source)
        waivers.append(Waiver(node=raw['node'], property=raw['property'], reason=raw['reason'].strip(),
                              scenario=raw.get('scenario', '*'), max_delta=raw.get('max_delta'), issue=raw.get('issue'),
                              target=raw.get('target', '*')))
    return Tolerances(values=values, waivers=waivers, reasons=reasons, source=source)


def load(path: Path, defaults: dict | None = None) -> Tolerances:
    if not path.is_file():
        return parse('', defaults, source='defaults')
    return parse(path.read_text(encoding='utf-8'), defaults, source=str(path))
