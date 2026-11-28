"""render: run the Flutter probe against reference packs and write candidate packs (#78)."""
from __future__ import annotations

import tempfile
from pathlib import Path

from .. import candidate, components, config, flutter, pack
from ..errors import ToolError
from . import add_component, add_scenario, add_target

HELP = 'Render the Flutter scene against the reference pack timeline and write a candidate pack.'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    add_target(parser)
    parser.add_argument('--out', help='directory for the candidate packs (must not exist); default a fresh temp dir')


def render(component: components.Component, scenarios: list[str] | None, target: str, out: Path | None,
           project: Path | None = None) -> dict:
    """Render candidates; returns the command's JSON fields (without ok)."""
    if target != 'tester':
        raise ToolError('not_implemented', f'--target {target} is not implemented yet (tracked in #87).', issue=87)
    references = component.scenario_dirs(scenarios)
    if not references:
        raise ToolError('pack_missing', f'No reference packs for {component.id} under {component.packs_dir}.')
    for ref in references:
        problems, _ = pack.validate(ref)
        if problems:
            raise ToolError('pack_invalid', f'Reference pack {ref} is invalid', problems=[str(p) for p in problems])
    if out is None:
        out = Path(tempfile.mkdtemp(prefix='wpfidelity-render-'))
    else:
        out = out.resolve()
        if out.exists():
            raise ToolError('usage', f'--out {out} already exists; render never overwrites.', path=str(out))
        out.mkdir(parents=True)
    cfg = component.cfg
    exe = flutter.executable(cfg.machine.get('flutter'))
    raw = out / '.raw'
    flutter.run_probe(component, [(r.name, r) for r in references], raw, flutter=exe,
                      segoe_dir=cfg.machine.get('segoe_wp_dir'), project=project)
    version = flutter.version(exe)
    candidates, fonts = [], set()
    for ref in references:
        dest = out / component.id / ref.name
        meta = candidate.finalize(raw / ref.name, ref, dest, target=target, flutter_version=version)
        problems, _ = pack.validate(dest)
        if problems:
            raise ToolError('internal_error', f'Candidate pack {dest} is invalid', problems=[str(p) for p in problems])
        fonts.add(meta['producer']['font'])
        candidates.append(ref.name)
    notes = []
    if 'selawik-fallback' in fonts:
        notes.append({'code': 'font_fallback',
                      'message': 'Segoe WP was not found; rendered with Selawik. Text checks are not meaningful (set machine.segoe_wp_dir).'})
    return {'component': component.id, 'target': target, 'candidate': str(out / component.id),
            'font': sorted(fonts)[0] if len(fonts) == 1 else sorted(fonts), 'flutter': version,
            'scenarios': candidates, 'notes': notes}


def run(args):
    cfg = config.load()
    component = components.load(args.component, cfg)
    fields = render(component, args.scenario, args.target, Path(args.out) if args.out else None)
    return {'ok': True, **fields}
