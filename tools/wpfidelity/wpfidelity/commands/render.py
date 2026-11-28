"""render: run the Flutter probe against reference packs and write candidate packs (#78)."""
from __future__ import annotations

import tempfile
from pathlib import Path

from .. import candidate, chrome, components, config, flutter, pack, web
from ..errors import ToolError
from . import add_component, add_scenario, add_target

HELP = 'Render the Flutter scene against the reference pack timeline and write a candidate pack.'
REPORTS_ELAPSED = True
SINGLE_TARGETS = ('tester', 'chrome')


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    add_target(parser)
    parser.add_argument('--out', help='directory for the candidate packs (must not exist); default a fresh temp dir')


def render(component: components.Component, scenarios: list[str] | None, target: str, out: Path | None,
           project: Path | None = None, *, fallback_font: bool = False, extra_still_times: dict | None = None) -> dict:
    """Render candidates for one target ('tester' or 'chrome'); returns the command's JSON fields (without ok).

    fallback_font forces Selawik (regression goldens, #88); extra_still_times adds stills per scenario.
    """
    if target not in SINGLE_TARGETS:
        raise ToolError('usage', f'render() takes one target, not {target!r}; use targets_for() for "all".')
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
    pairs = [(r.name, r) for r in references]
    if target == 'tester':
        segoe = None if fallback_font else cfg.machine.get('segoe_wp_dir')
        flutter.run_probe(component, pairs, raw, flutter=exe, segoe_dir=segoe, project=project,
                          extra_still_times=extra_still_times)
        extra = {}
    else:
        if project is not None:
            raise ToolError('not_implemented', '--baseline with --target chrome is not supported yet; use --target tester.')
        web.run_probe(component, pairs, raw, flutter=exe, segoe=None if fallback_font else cfg.machine.get('segoe_wp_dir'),
                      extra_still_times=extra_still_times)
        extra = {'renderer': web.RENDERER, 'chrome': chrome.VERSION}
    version = flutter.version(exe)
    candidates, fonts = [], set()
    for ref in references:
        dest = out / component.id / ref.name
        meta = candidate.finalize(raw / ref.name, ref, dest, target=target, flutter_version=version, **extra)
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
            'scenarios': candidates, 'notes': notes, **extra}


def targets_for(target: str) -> list[str]:
    return list(SINGLE_TARGETS) if target == 'all' else [target]


def run(args):
    cfg = config.load()
    component = components.load(args.component, cfg)
    targets = targets_for(args.target)
    if len(targets) == 1:
        return {'ok': True, **render(component, args.scenario, targets[0], Path(args.out) if args.out else None)}
    out = Path(args.out) if args.out else None
    results = {t: render(component, args.scenario, t, out / t if out else None) for t in targets}
    notes = [n for r in results.values() for n in r.pop('notes')]
    return {'ok': True, 'component': component.id, 'target': 'all', 'targets': results, 'notes': notes}
