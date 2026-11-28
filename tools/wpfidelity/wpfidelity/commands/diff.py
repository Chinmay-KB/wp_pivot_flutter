"""diff: compare candidate packs with the reference packs and source spec (#79)."""
from __future__ import annotations

import json
from pathlib import Path

from .. import components, config, frames, pack, scoring
from ..diff import Differ, collapse, pixel_checks
from ..errors import ToolError
from ..findings import summarize
from . import add_component, add_max_findings, add_scenario, add_target
from . import render as render_cmd

HELP = 'Compare a candidate pack against the reference pack and spec; return ranked findings.'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    add_target(parser)
    add_max_findings(parser)
    parser.add_argument('--candidate', help='candidate root from `render` (<out>/<component>); default: render now')
    parser.add_argument('--pixels', choices=('auto', 'on', 'off'), default='auto', help='pixel diff (auto: when frames exist)')


def compare(component: components.Component, candidate_root: Path, scenarios: list[str] | None, target: str,
            pixel_mode: str = 'off'):
    """Run every comparison. Returns (differ, compared scenario names, candidate font, still results)."""
    spec = json.loads(component.spec_path.read_text(encoding='utf-8')) if component.spec_path.is_file() else None
    differ = Differ(component, component.tolerances(), spec, target)
    compared, fonts, stills = [], set(), []
    unavailable = []
    for ref_dir in component.scenario_dirs(scenarios):
        cand_dir = candidate_root / ref_dir.name
        if not (cand_dir / 'pack.json').is_file():
            raise ToolError('pack_missing', f'No candidate pack for {ref_dir.name} under {candidate_root}', path=str(cand_dir))
        problems, _ = pack.validate(cand_dir)
        if problems:
            raise ToolError('pack_invalid', f'Candidate pack {cand_dir} is invalid', problems=[str(p) for p in problems])
        ref, cand = pack.load(ref_dir), pack.load(cand_dir)
        if cand.meta['kind'] != 'candidate' or ref.meta['kind'] != 'reference':
            raise ToolError('pack_invalid', f'{ref_dir.name}: expected a reference and a candidate pack')
        font = cand.meta['producer'].get('font', 'selawik-fallback')
        fonts.add(font)
        differ.static(ref_dir.name, ref, cand, font_verified=font == 'segoe-wp')
        differ.motion(ref_dir.name, ref, cand)
        differ.reference_vs_spec(ref_dir.name, ref)
        if pixel_mode != 'off':
            available, reason = frames.ensure(ref)
            if available:
                # A candidate without stills gets missing_still findings, not a silent skip.
                stills += pixel_checks(differ, ref_dir.name, ref, cand, font == 'segoe-wp')
            elif pixel_mode == 'on' and not available:
                raise ToolError('environment', f'{ref_dir.name}: reference frames unavailable: {reason}')
            else:
                unavailable.append(f'{ref_dir.name}: {reason or "the candidate has no stills"}')
        compared.append(ref_dir.name)
    if unavailable:
        differ.result.notes.append({'code': 'frames_unavailable',
                                    'message': 'Pixel diff skipped; structured checks still ran. ' + '; '.join(unavailable)})
    return differ, compared, fonts, stills


def diff_fields(component, candidate_root, scenarios, target, max_findings, pixel_mode: str = 'off') -> dict:
    differ, compared, fonts, stills = compare(component, candidate_root, scenarios, target, pixel_mode)
    pixel_info = {'status': 'off' if pixel_mode == 'off' else ('compared' if stills else 'frames_unavailable')}
    if stills:
        from .. import pixels
        sheet = pixels.contact_sheet(stills, candidate_root.parent / 'pixels' / f'contact-{component.id}.png',
                                     crop_to=_crop(stills, component, candidate_root))
        pixel_info.update(contact_sheet=str(sheet), stills=len(stills),
                          differing_px=sum(s.differing for s in stills), compared_px=sum(s.compared for s in stills))
    findings = collapse(differ.result.findings)
    summary = summarize(findings, max_findings)
    checks = differ.result.checks
    notes = list(differ.result.notes)
    if fonts != {'segoe-wp'}:
        notes.append({'code': 'text_unverified',
                      'message': 'The candidate was rendered without Segoe WP: text findings are reported as unverified '
                                 'and do not fail. Install Segoe WP (machine.segoe_wp_dir) to verify typography.'})
    return {
        'ok': summary['counts']['total'] == 0,
        'component': component.id,
        'target': target,
        'candidate': str(candidate_root),
        'scenarios': compared,
        'font': sorted(fonts)[0] if len(fonts) == 1 else sorted(fonts),
        **summary,
        'checks': {'total': len(checks), 'passed': sum(c.passed for c in checks)},
        'pixels': pixel_info,
        'score': {**scoring.describe(), **scoring.score_checks(checks, fonts == {'segoe-wp'}),
                  'worst': summary['findings'][0] if summary['findings'] else None},
        'notes': notes,
    }


def _crop(stills, component, candidate_root):
    """Contact-sheet crop: the compared area of every still, plus a margin."""
    from .. import pixels
    rects = []
    for s in stills:
        ref = pack.load(component.packs_dir / s.scenario)
        cand = pack.load(candidate_root / s.scenario)
        area, _ = pixels.compare_area(ref, cand, Differ(component, component.tolerances(), None).root_part,
                                      list(component.mapping['instances']))
        rects += area
    if not rects:
        return None
    return (max(0, min(r[0] for r in rects) - 8), max(0, min(r[1] for r in rects) - 8),
            max(r[2] for r in rects) + 8, max(r[3] for r in rects) + 8)


def run(args):
    if args.target == 'all':
        if args.candidate:
            raise ToolError('usage', '--candidate needs a single --target')
        per = {}
        for target in render_cmd.targets_for('all'):
            args.target = target
            per[target] = run(args)
        args.target = 'all'
        notes = [n for f in per.values() for n in f.pop('notes')]
        return {'ok': all(f['ok'] for f in per.values()), 'component': args.component, 'target': 'all',
                'targets': per, 'notes': notes}
    cfg = config.load()
    component = components.load(args.component, cfg)
    if args.candidate:
        candidate_root = Path(args.candidate).resolve()
        if not candidate_root.is_dir():
            raise ToolError('pack_missing', f'No candidate directory at {candidate_root}', path=str(candidate_root))
        render_notes = []
    else:
        rendered = render_cmd.render(component, args.scenario, args.target, None)
        candidate_root = Path(rendered['candidate'])
        render_notes = rendered['notes']
    pixel_mode = {'auto': 'auto', 'on': 'on', 'off': 'off'}[args.pixels]
    fields = diff_fields(component, candidate_root, args.scenario, args.target, args.max_findings, pixel_mode)
    fields['notes'] = render_notes + fields['notes']
    return fields
