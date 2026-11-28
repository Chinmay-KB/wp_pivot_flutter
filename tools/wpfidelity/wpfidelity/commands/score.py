"""score: deterministic fidelity score per category, component and package (#89)."""
from __future__ import annotations

import datetime as _dt
import json
import subprocess
from pathlib import Path

from .. import components, config, scoring
from ..errors import ToolError
from . import add_component, add_target
from . import check as check_cmd
from . import render as render_cmd

HELP = 'Compute the fidelity score (see scoring.toml) per category, component and package.'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser, allow_all=True)
    add_target(parser)
    parser.add_argument('--baseline', metavar='GIT_REF', help='report score deltas against GIT_REF')
    parser.add_argument('--write-scoreboard', action='store_true',
                        help='regenerate research/fidelity/SCOREBOARD.md and scoreboard.json from this run')
    parser.add_argument('--append-history', action='store_true',
                        help='also append this run to research/fidelity/history.jsonl (run on each merge to master)')
    parser.add_argument('--pixels', choices=('auto', 'on', 'off'), default='auto', help='pixel diff (auto: when frames exist)')


def component_score(component, target: str, pixel_mode: str, project: Path | None = None) -> dict:
    fields = check_cmd.check_component(component, None, target, 10, pixel_mode, project=project)
    s = fields['score']
    return {'component': component.id, 'target': target, 'score': s['score'], 'raw': s['raw'],
            'categories': s['categories'], 'all_within_tolerance': s['all_within_tolerance'],
            'verified_typography': s['verified_typography'], 'checks': fields['checks'],
            'worst': s['worst'], 'font': fields['font']}


def _deltas(now: dict, before: dict) -> dict:
    out = {'score': round(now['score'] - before['score'], 2), 'categories': {}}
    for name, cat in now['categories'].items():
        b = before['categories'].get(name, {})
        if 'score' in cat and 'score' in b:
            out['categories'][name] = round(100 * (cat['score'] - b['score']), 2)
    return out


def _commit(repo: Path, ref: str = 'HEAD') -> str:
    return subprocess.run(['git', 'rev-parse', '--short', ref], cwd=repo, capture_output=True, text=True).stdout.strip()


def write_scoreboard(cfg, results: list, package: float, missing: list, description: dict, history: bool,
                     baseline_rows: list | None = None) -> dict:
    out = cfg.path('scoreboard')
    out.mkdir(parents=True, exist_ok=True)
    commit = _commit(cfg.repo)
    board = {'score_version': description['score_version'], 'commit': commit, 'package': package,
             'missing': missing, 'weights': description['weights'], 'spans': description['spans'],
             'rows': [{k: r[k] for k in ('component', 'target', 'score', 'categories', 'all_within_tolerance',
                                         'verified_typography', 'font')} for r in results]}
    (out / 'scoreboard.json').write_text(json.dumps(board, indent=2) + '\n', encoding='utf-8', newline='\n')
    hist = out / 'history.jsonl'
    if history and baseline_rows:
        # The baseline run, recorded at its own commit, before the current run.
        by_commit = {}
        for b in baseline_rows:
            by_commit.setdefault(b['commit'], []).append(b)
        with open(hist, 'a', encoding='utf-8', newline='\n') as f:
            for c, rows in by_commit.items():
                f.write(json.dumps({'date': _dt.date.today().isoformat(), 'commit': c[:7], 'score_version': description['score_version'],
                                    'package': round(sum(r['score'] for r in rows) / len(rows), 2), 'baseline_of': commit,
                                    'rows': [{k: r[k] for k in ('component', 'target', 'score')} for r in rows]}) + '\n')
    if history:
        entry = {'date': _dt.date.today().isoformat(), 'commit': commit, 'score_version': description['score_version'],
                 'package': package, 'rows': [{k: r[k] for k in ('component', 'target', 'score')} for r in results]}
        with open(hist, 'a', encoding='utf-8', newline='\n') as f:
            f.write(json.dumps(entry) + '\n')
    rows = []
    for r in results:
        cats = r['categories']

        def cell(name):
            c = cats.get(name, {})
            return f"{100 * c['score']:.1f}" if 'score' in c else c.get('status', '-').replace('_', ' ')
        rows.append(f"| {r['component']} | {r['target']} | **{r['score']:.2f}** | " + ' | '.join(
            cell(n) for n in description['weights']) + f" | {r['font']} |")
    history_rows = []
    if hist.is_file():
        for line in hist.read_text(encoding='utf-8').splitlines()[-20:]:
            h = json.loads(line)
            history_rows.append(f"| {h['date']} | {h['commit']} | {h['package']:.2f} | " +
                                ', '.join(f"{x['component']} ({x['target']}) {x['score']:.2f}" for x in h['rows']) + ' |')
    md = [
        '# Fidelity scoreboard', '',
        f"Generated by `wpfidelity score --all --write-scoreboard` at commit `{commit}`. "
        f"Score version {description['score_version']} (`tools/wpfidelity/scoring.toml`).", '',
        f"**Package score: {package:.2f}**" + (f" (uncaptured, counted as 0: {', '.join(missing)})" if missing else ''), '',
        '| component | target | score | ' + ' | '.join(description['weights']) + ' | font |',
        '|---|---|---:|' + '---:|' * len(description['weights']) + '---|',
        *rows, '',
        '## What the score measures', '',
        'Every structured, pixel and motion check against the **native emulator reference** scores 1 within tolerance, '
        'falling linearly to 0 at tolerance plus a span (' + ', '.join(f'{k} {v}' for k, v in description['spans'].items()
                                                                        if k != 'none') + '). '
        'Categories are weighted (' + ', '.join(f'{k} {v}' for k, v in description['weights'].items()) + '). '
        'A component shows 100 only when every check is within tolerance (otherwise at most 99.9); waived findings '
        'still cost points. Typography counts only with Segoe WP.', '',
        'It does **not** measure hardware latency or feel (the reference is the Windows Phone 8.1 emulator; see #45), '
        'behaviour no scenario exercises, or controls without reference packs (they count as 0).', '',
        '## History', '',
        '| date | commit | package | components |', '|---|---|---:|---|', *history_rows, '',
    ]
    (out / 'SCOREBOARD.md').write_text('\n'.join(md), encoding='utf-8', newline='\n')
    return {'scoreboard': str(out / 'SCOREBOARD.md'), 'json': str(out / 'scoreboard.json')}


def run(args):
    cfg = config.load()
    config_ = scoring.load()
    shipped = config_.get('package', {}).get('components', [])
    ids = [args.component] if args.component else sorted(set(components.all_ids(cfg)) | set(shipped))
    if args.component and args.all:
        raise ToolError('usage', 'Give exactly one of COMPONENT or --all.')
    description = scoring.describe()
    results, per_component, notes = [], {}, []
    known = set(components.all_ids(cfg))
    for cid in ids:
        if cid not in known:
            per_component[cid] = None  # shipped control not yet set up for the testbench
            continue
        component = components.load(cid, cfg)
        if not component.scenario_dirs():
            per_component[cid] = None
            continue
        for target in render_cmd.targets_for(args.target):
            r = component_score(component, target, args.pixels)
            if args.baseline:
                base, commit = None, None
                with _baseline_tree(cfg, args.baseline) as (tree, commit):
                    base = component_score(component, target, args.pixels, project=tree)
                r['baseline'] = {'ref': args.baseline, 'commit': commit, 'score': base['score'],
                                 'categories': base['categories'], 'delta': _deltas(r, base)}
            if not r['verified_typography']:
                notes.append({'code': 'typography_unverified',
                              'message': f'{cid} ({target}): typography is UNVERIFIED and excluded from the score '
                                         '(rendered without Segoe WP).'})
            results.append(r)
            per_component.setdefault(cid, r['score'])
            per_component[cid] = min(per_component[cid], r['score'])
    package, missing = scoring.package_score(per_component)
    out = {'ok': True, **description, 'package': package, 'missing': missing, 'components': results, 'notes': notes}
    lowest = sorted((r for r in results), key=lambda r: r['score'])
    out['lowest'] = [{'component': r['component'], 'target': r['target'], 'score': r['score'], 'worst': r['worst']}
                     for r in lowest[:5]]
    if args.write_scoreboard:
        baseline_rows = [{'component': r['component'], 'target': r['target'], 'score': r['baseline']['score'],
                          'commit': r['baseline']['commit']} for r in results if 'baseline' in r]
        out.update(write_scoreboard(cfg, results, package, missing, description, args.append_history, baseline_rows))
    return out


class _baseline_tree:
    """Temporary worktree of REF with the current probe and scenes overlaid (as check --baseline)."""

    def __init__(self, cfg, ref):
        self.cfg, self.ref = cfg, ref

    def __enter__(self):
        import shutil
        import tempfile
        repo = self.cfg.repo
        self.commit = check_cmd.git(repo, 'rev-parse', '--verify', f'{self.ref}^{{commit}}')
        self.tree = Path(tempfile.mkdtemp(prefix='wpfidelity-score-')) / 'tree'
        check_cmd.git(repo, 'worktree', 'add', '--detach', str(self.tree), self.commit)
        for rel in check_cmd.OVERLAY:
            shutil.rmtree(self.tree / rel, ignore_errors=True)
            shutil.copytree(repo / rel, self.tree / rel)
        return self.tree, self.commit

    def __exit__(self, *exc):
        try:
            check_cmd.git(self.cfg.repo, 'worktree', 'remove', '--force', str(self.tree))
        except ToolError:
            check_cmd.git(self.cfg.repo, 'worktree', 'prune')
