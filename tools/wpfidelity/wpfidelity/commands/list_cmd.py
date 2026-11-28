"""list: components, scenarios, pack status and tolerance summary (#81)."""
from __future__ import annotations

import json

from .. import components, config, native, pack
from ..errors import ToolError
from ..tolerances import DEFAULTS

HELP = 'List components, scenarios, pack status and tolerance summary.'


def configure(parser):
    parser.add_argument('component', nargs='?', help='limit to one component')


def fixture_hash(component) -> str | None:
    fixture = component.cfg.repo / component.meta.get('fixture', '')
    if not fixture.is_dir():
        return None
    probe = component.cfg.repo / 'tools' / 'wpfidelity' / 'native' / 'FidelityProbe.cs'
    return native.fixture_source_sha256(fixture, [probe] if probe.is_file() else [])


def describe(component) -> dict:
    cfg = component.cfg
    plan_path = cfg.repo / component.meta.get('scenarios', '')
    planned = []
    if plan_path.is_file():
        planned = [s['id'] for s in json.loads(plan_path.read_text(encoding='utf-8-sig'))['scenarios']]
    current = fixture_hash(component)
    captured = {p.name: p for p in component.scenario_dirs()}
    scenarios = []
    for sid in sorted(set(planned) | set(captured)):
        entry = {'id': sid, 'planned': sid in planned}
        if sid not in captured:
            entry.update(pack='missing', frames='none')
        else:
            p = pack.load(captured[sid])
            recorded = p.meta['producer'].get('fixture_source_sha256')
            entry['pack'] = 'stale' if current and recorded and recorded != current else 'present'
            if not p.frames or not p.frames['frames']:
                entry['frames'] = 'none'
            elif p.frames_available():
                entry['frames'] = 'present'
            else:
                entry['frames'] = 'bundle' if p.frames.get('bundle') else 'missing'
            entry['captured_with'] = {k: p.meta['producer'].get(k) for k in ('os', 'toolkit', 'probe_version')}
        scenarios.append(entry)
    tol = component.tolerances()
    overrides = {k: v for k, v in tol.values.items() if abs(v - DEFAULTS[k]) > 1e-12}
    return {
        'component': component.id,
        'title': component.meta.get('title'),
        'widget': component.meta.get('widget'),
        'fixture': component.meta.get('fixture'),
        'fixture_source_sha256': current,
        'spec': 'present' if component.spec_path.is_file() else 'missing',
        'scenarios': scenarios,
        'tolerances': {'source': tol.source, 'overrides': overrides, 'reasons': tol.reasons, 'waivers': len(tol.waivers)},
    }


def run(args):
    cfg = config.load()
    ids = [args.component] if args.component else components.all_ids(cfg)
    if not ids:
        raise ToolError('config_invalid', f'No components under {cfg.components_dir}')
    out = [describe(components.load(cid, cfg)) for cid in ids]
    notes = []
    stale = [f"{c['component']}/{s['id']}" for c in out for s in c['scenarios'] if s['pack'] == 'stale']
    if stale:
        notes.append({'code': 'stale_packs', 'message': f'Fixture source changed since capture: {stale}. Recapture to refresh.'})
    return {'ok': True, 'components': out, 'notes': notes}
