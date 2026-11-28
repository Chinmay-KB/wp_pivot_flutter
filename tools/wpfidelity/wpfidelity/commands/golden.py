"""golden: Flutter regression goldens (stills, frame strips, numeric data) (#88)."""
from __future__ import annotations

from .. import components, config, goldens
from ..errors import ToolError
from ..findings import summarize
from . import add_component, add_max_findings, add_scenario, add_target, require_component
from . import render as render_cmd

HELP = 'Check or update the Flutter regression goldens (not the native reference).'
REPORTS_ELAPSED = True


def configure(parser):
    parser.add_argument('action', choices=('check', 'update'))
    add_component(parser, allow_all=True)
    add_scenario(parser)
    add_target(parser)
    add_max_findings(parser)
    parser.add_argument('--reason', help='required for update: why the rendering is meant to change')


def run(args):
    ids = require_component(args)
    cfg = config.load()
    ids = ids or [c for c in components.all_ids(cfg) if components.load(c, cfg).scenario_dirs()]
    targets = render_cmd.targets_for(args.target)
    if args.action == 'update':
        if not args.reason:
            raise ToolError('usage', 'golden update needs --reason: why the rendering is meant to change')
        updated = [goldens.update(components.load(c, cfg), t, args.scenario, args.reason) for c in ids for t in targets]
        return {'ok': True, 'action': 'update', 'updated': updated}
    results, findings, stale, notes = [], [], [], []
    for cid in ids:
        component = components.load(cid, cfg)
        per_target = {}
        for t in targets:
            r = goldens.check(component, t, args.scenario)
            per_target[t] = r
            findings += r['findings']
            stale += [dict(s, component=cid, target=t) for s in r['stale']]
            results.append({'component': cid, 'target': t, 'scenarios': r['scenarios'], 'candidate': r['candidate'],
                            'findings': len(r['findings']), 'stale': len(r['stale'])})
        if set(per_target) == {'tester', 'chrome'}:
            from pathlib import Path
            common = sorted(set(per_target['tester']['scenarios']) & set(per_target['chrome']['scenarios']))
            cross, cross_notes = goldens.cross_target(component, Path(per_target['tester']['candidate']),
                                                      Path(per_target['chrome']['candidate']), common)
            findings += cross
            notes += cross_notes
    if stale:
        raise ToolError('golden_stale', 'Goldens were recorded with a different Flutter, Chrome, renderer or font: '
                                        'they are stale, not failing. Review and run `golden update`.', stale=stale)
    summary = summarize(findings, args.max_findings)
    return {'ok': summary['counts']['total'] == 0, 'action': 'check', 'components': results, **summary, 'notes': notes}
