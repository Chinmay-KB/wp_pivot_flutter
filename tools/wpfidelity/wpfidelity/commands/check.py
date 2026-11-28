"""check: render + diff (+ pixel diff); the command an agent loops on (#81)."""
from __future__ import annotations

import shutil
import subprocess
import tempfile
from pathlib import Path

from .. import components, config
from ..errors import ToolError
from ..findings import CATEGORIES
from . import add_component, add_max_findings, add_scenario, add_target, require_component
from . import diff as diff_cmd
from . import render as render_cmd

HELP = 'Render, diff and pixel-diff; exit 0 when every finding is within tolerance, 1 otherwise.'
REPORTS_ELAPSED = True
OVERLAY = ('tools/wpfidelity/flutter', 'tools/wpfidelity/components')


def configure(parser):
    add_component(parser, allow_all=True)
    add_scenario(parser)
    add_target(parser)
    add_max_findings(parser)
    parser.add_argument('--baseline', metavar='GIT_REF', help='also check GIT_REF and report only findings that changed')
    parser.add_argument('--candidate', help='reuse a candidate root from `render` instead of rendering (single component)')
    parser.add_argument('--pixels', choices=('auto', 'on', 'off'), default='auto', help='pixel diff (auto: when frames exist)')


def check_component(component, scenarios, target, max_findings, pixel_mode, candidate=None, project=None) -> dict:
    if candidate is None:
        rendered = render_cmd.render(component, scenarios, target, None, project=project)
        candidate, notes = Path(rendered['candidate']), rendered['notes']
    else:
        notes = []
    fields = diff_cmd.diff_fields(component, Path(candidate), scenarios, target, max_findings, pixel_mode)
    fields['notes'] = notes + fields['notes']
    return fields


def git(repo: Path, *args) -> str:
    result = subprocess.run(['git', *args], cwd=repo, capture_output=True, text=True, timeout=300)
    if result.returncode:
        raise ToolError('environment', f'git {" ".join(args)} failed', stderr_tail=result.stderr.splitlines()[-10:])
    return result.stdout.strip()


def check_baseline(component, ref: str, scenarios, target, max_findings, pixel_mode) -> tuple[dict, str]:
    """Render the widget code at `ref` with the current probe, scenes and packs; diff it the same way.

    Only lib/ (and pubspec) come from `ref`: the probe and component scenes are
    overlaid from the working tree so both sides are measured identically.
    """
    repo = component.cfg.repo
    commit = git(repo, 'rev-parse', '--verify', f'{ref}^{{commit}}')
    tmp = Path(tempfile.mkdtemp(prefix='wpfidelity-baseline-'))
    tree = tmp / 'tree'
    git(repo, 'worktree', 'add', '--detach', str(tree), commit)
    try:
        for rel in OVERLAY:
            shutil.rmtree(tree / rel, ignore_errors=True)
            shutil.copytree(repo / rel, tree / rel)
        return check_component(component, scenarios, target, 10_000, pixel_mode, project=tree), commit
    finally:
        try:
            git(repo, 'worktree', 'remove', '--force', str(tree))
        except ToolError:
            shutil.rmtree(tree, ignore_errors=True)
            git(repo, 'worktree', 'prune')


def changes(before: dict, after: dict) -> dict:
    def index(fields):
        return {(f['id'], f.get('target', 'tester')): f for f in fields['findings']}
    a, b = index(before), index(after)
    changed = [{'before': a[k], 'after': b[k]} for k in sorted(set(a) & set(b))
               if (a[k]['actual'], a[k]['delta'], a[k]['waived']) != (b[k]['actual'], b[k]['delta'], b[k]['waived'])]
    return {'added': [b[k] for k in sorted(set(b) - set(a))], 'removed': [a[k] for k in sorted(set(a) - set(b))],
            'changed': changed}


def run(args):
    ids = require_component(args)
    cfg = config.load()
    ids = ids or components.all_ids(cfg)
    if args.candidate and len(ids) != 1:
        raise ToolError('usage', '--candidate needs a single component')
    results, findings, notes, missing = [], [], [], []
    targets = render_cmd.targets_for(args.target)
    if args.candidate and len(targets) != 1:
        raise ToolError('usage', '--candidate needs a single --target')
    for cid, target in [(c, t) for c in ids for t in targets]:
        component = components.load(cid, cfg)
        if not component.scenario_dirs(args.scenario if not args.all else None):
            if cid not in missing:
                missing.append(cid)
            continue
        if args.baseline:
            current = check_component(component, args.scenario, target, 10_000, args.pixels, args.candidate)
            base, commit = check_baseline(component, args.baseline, args.scenario, target, 10_000, args.pixels)
            delta = changes(base, current)
            ok = not any(delta.values())
            results.append({'component': cid, 'target': target, 'ok': ok, 'counts': current['counts'],
                            'baseline': {'ref': args.baseline, 'commit': commit, 'counts': base['counts']},
                            'changed': {k: v[:args.max_findings] for k, v in delta.items()},
                            'changed_counts': {k: len(v) for k, v in delta.items()},
                            'candidate': current['candidate'], 'baseline_candidate': base['candidate']})
            notes += current['notes']
            continue
        fields = check_component(component, args.scenario, target, args.max_findings * 10, args.pixels, args.candidate)
        results.append({'component': cid, 'target': target, 'ok': fields['ok'], 'counts': fields['counts'],
                        'score': fields['score']['score'], 'score_version': fields['score']['score_version'],
                        'checks': fields['checks'], 'pixels': fields['pixels'], 'font': fields['font'],
                        'candidate': fields['candidate']})
        findings += fields['findings']
        notes += fields['notes']
    if missing:
        notes.append({'code': 'uncaptured', 'message': f'No reference packs for {missing}; capture them first.'})
    if not results:
        raise ToolError('pack_missing', 'Nothing to check: no component has reference packs.', missing=missing)
    order = {c: i for i, c in enumerate(CATEGORIES)}
    findings.sort(key=lambda f: (f.get('waived', False) or f.get('unverified', False), order[f['category']]))  # stable: keeps each component's ranking
    seen, unique_notes = set(), []
    for n in notes:
        if (n['code'], n['message']) not in seen:
            seen.add((n['code'], n['message']))
            unique_notes.append(n)
    out = {'ok': all(r['ok'] for r in results), 'components': results, 'notes': unique_notes}
    if not args.baseline:
        out['findings'] = findings[:args.max_findings]
        out['truncated'] = len(findings) > args.max_findings
    return out
