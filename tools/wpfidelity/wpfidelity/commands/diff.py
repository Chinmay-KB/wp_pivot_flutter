"""diff: compare candidate packs with the reference packs and source spec (#79)."""
from __future__ import annotations

import json
from pathlib import Path

from .. import components, config, pack
from ..diff import Differ, collapse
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


def compare(component: components.Component, candidate_root: Path, scenarios: list[str] | None, target: str):
    """Run every comparison. Returns (differ, compared scenario names, candidate font)."""
    spec = json.loads(component.spec_path.read_text(encoding='utf-8')) if component.spec_path.is_file() else None
    differ = Differ(component, component.tolerances(), spec, target)
    compared, fonts = [], set()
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
        compared.append(ref_dir.name)
    return differ, compared, fonts


def diff_fields(component, candidate_root, scenarios, target, max_findings) -> dict:
    differ, compared, fonts = compare(component, candidate_root, scenarios, target)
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
        'pixels': {'status': 'off'},
        'notes': notes,
    }


def run(args):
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
    fields = diff_fields(component, candidate_root, args.scenario, args.target, args.max_findings)
    fields['notes'] = render_notes + fields['notes']
    return fields
