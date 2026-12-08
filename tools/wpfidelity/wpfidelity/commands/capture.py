"""capture: build, deploy and run a native fixture, export a reference pack. Needs the emulator (#76)."""
from __future__ import annotations

import hashlib
import shutil
import subprocess
import tempfile
from pathlib import Path

from .. import components, config, emulator, motion, native, pack
from ..errors import ToolError
from . import add_component, add_scenario

HELP = 'Capture reference packs from the native fixture on the emulator (Windows + WP SDK + Glance only).'
REPORTS_ELAPSED = True
AFTER_STILL_MS = 1000.0  # the "after" rest still is stamped this long after the last motion row


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    parser.add_argument('--glance-app', help='path to the Glance app checkout (contains wpmirror/)')
    parser.add_argument('--msbuild', help='MSBuild.exe (default: machine.msbuild)')
    parser.add_argument('--out', help='pack root to write into (default: the configured packs directory)')
    parser.add_argument('--repeat', type=int, default=1, help='capture each scenario N times; keep the first and report reproducibility')
    parser.add_argument('--replace', action='store_true', help='replace existing reference packs')
    parser.add_argument('--skip-build', action='store_true', help='deploy the existing XAP without rebuilding')
    parser.add_argument('--keep-runs', metavar='DIR', help='also keep every run (export, stills, pack) under DIR for inspection')


def build_fixture(component: components.Component, msbuild: str) -> Path:
    fixture = component.cfg.repo / component.meta['fixture']
    script = fixture / 'build.ps1'
    if not script.is_file():
        raise ToolError('config_invalid', f'{fixture} has no build.ps1')
    result = subprocess.run(['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', str(script), '-MSBuild', msbuild],
                            capture_output=True, text=True, timeout=900)
    if result.returncode:
        raise ToolError('build_failed', f'Fixture build failed: {script}', stderr_tail=(result.stdout + result.stderr).splitlines()[-25:])
    return find_xap(fixture)


def find_xap(fixture: Path) -> Path:
    xaps = sorted((fixture / 'bin' / 'Release').glob('*.xap'))
    if not xaps:
        raise ToolError('build_failed', f'No XAP under {fixture / "bin" / "Release"}')
    return xaps[0]


def run_once(glance: emulator.Glance, component: components.Component, plan: dict, scenario: dict,
             workdir: Path, xap_sha256: str) -> Path:
    """One capture of one scenario into workdir/pack/<scenario>; returns the pack directory."""
    product_id = plan['product_id']
    glance.launch(product_id)
    rest = emulator.wait_for_rest(glance, minimum_s=1.0)
    for action in scenario['actions']:
        emulator.act(glance, action)
    after = emulator.wait_for_rest(glance, minimum_s=max(0.5, float(plan.get('post_roll_seconds', 1.0))))
    for action in scenario.get('cleanup_actions', [{'op': 'key', 'name': 'back'}]):
        emulator.act(glance, action)
    emulator.wait_for_rest(glance, minimum_s=1.5)
    export = glance.export_storage(product_id, workdir / 'export')

    out = workdir / 'pack' / scenario['id']
    stills = workdir / 'stills'
    stills.mkdir(parents=True, exist_ok=True)
    (stills / 'rest.png').write_bytes(rest)
    (stills / 'after.png').write_bytes(after)
    meta = native.convert(export, component, scenario['id'], out, xap_sha256=xap_sha256)
    reference = pack.load(out)
    last = max([r['t_ms'] for r in reference.motion] + [r['t_ms'] for r in reference.inputs] + [0.0])
    frames = {'schema_version': 1, 'bundle': None, 'frames': []}
    for name, data, t, kind in (('rest.png', rest, -1.0, 'rest'), ('after.png', after, last + AFTER_STILL_MS, 'rest')):
        target = out / 'frames' / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        frames['frames'].append({'file': f'frames/{name}', 't_ms': t, 'sha256': hashlib.sha256(data).hexdigest(),
                                 'width': int.from_bytes(data[16:20], 'big'), 'height': int.from_bytes(data[20:24], 'big'),
                                 'kind': kind})
    # Re-write with frames so pack.json hashes cover them.
    base = {k: v for k, v in meta.items() if k != 'files'}
    pack.write(out, base, reference.tree, reference.motion, reference.inputs, frames,
               extra_files={'platform.json': (out / 'platform.json').read_text(encoding='utf-8')})
    return out


def reproducibility(first: Path, other: Path, tolerance_px: float) -> dict:
    a, b = pack.load(first), pack.load(other)
    tree_identical = (first / 'tree.json').read_bytes() == (other / 'tree.json').read_bytes()
    worst, onset_spread = 0.0, 0.0
    for node, prop in motion.keys(a.motion):
        c = motion.compare(motion.series(a.motion, node, prop), motion.series(b.motion, node, prop))
        worst = max(worst, c.max_abs)
        onset_spread = max(onset_spread, abs(c.delay))
    # Input-driven motion (drags) can only repeat as well as the injected input does:
    # the bridge paces swipe moves on host timers, so report the input path difference too.
    input_delta = 0.0
    for axis in ('x', 'y'):
        pa = [(r['t_ms'], r[axis]) for r in a.inputs]
        pb = [(r['t_ms'], r[axis]) for r in b.inputs]
        if pa and pb:
            input_delta = max(input_delta, max(abs(motion.value_at(pb, t) - v) for t, v in pa))
    return {'tree_identical': tree_identical, 'motion_max_delta_px': round(worst, 4),
            'onset_delta_ms': round(onset_spread, 3), 'input_max_delta_px': round(input_delta, 3),
            'motion_within_tolerance': worst <= tolerance_px + 1e-6}


def run(args):
    cfg = config.load({'glance_app': args.glance_app, 'msbuild': args.msbuild})
    component = components.load(args.component, cfg)
    if component.kind != 'probe':
        raise ToolError('usage', f'{component.id} is a {component.kind} component: it has no in-app probe, so its '
                                 'references are tracked from captured frames, not captured here.')
    plan = emulator.load_scenarios(cfg.repo / component.meta['scenarios'])
    selected = [s for s in plan['scenarios'] if not args.scenario or s['id'] in args.scenario]
    unknown = set(args.scenario or []) - {s['id'] for s in selected}
    if unknown or not selected:
        raise ToolError('unknown_scenario', f'Unknown scenario(s) {sorted(unknown)}', known=[s['id'] for s in plan['scenarios']])
    root = Path(args.out).resolve() / component.id if args.out else component.packs_dir
    existing = [s['id'] for s in selected if (root / s['id'] / 'pack.json').exists()]
    if existing and not args.replace:
        raise ToolError('usage', f'Reference packs already exist for {existing}; pass --replace to recapture.', existing=existing)
    if not cfg.machine.get('glance_app'):
        raise ToolError('environment', 'machine.glance_app is not set (wpfidelity.local.toml, WPFIDELITY_GLANCE_APP or --glance-app).')
    glance = emulator.Glance(Path(cfg.machine['glance_app']))
    xap = find_xap(cfg.repo / component.meta['fixture']) if args.skip_build else build_fixture(component, cfg.machine['msbuild'])
    xap_sha256 = pack.sha256_file(xap)
    tol = component.tolerances()['motion.px']
    results = []
    status = glance.open()
    try:
        glance.deploy(xap)
        for scenario in selected:
            runs = []
            with tempfile.TemporaryDirectory(prefix='wpfidelity-capture-') as tmp:
                for i in range(max(1, args.repeat)):
                    runs.append(run_once(glance, component, plan, scenario, Path(tmp) / f'run{i + 1}', xap_sha256))
                problems, notes = pack.validate(runs[0])
                if problems:
                    raise ToolError('pack_invalid', f'Captured pack for {scenario["id"]} is invalid',
                                    problems=[str(p) for p in problems])
                if args.keep_runs:
                    keep = Path(args.keep_runs) / scenario['id']
                    shutil.copytree(tmp, keep, dirs_exist_ok=True)
                target = root / scenario['id']
                if target.exists():
                    shutil.rmtree(target)
                shutil.copytree(runs[0], target)
                loaded = pack.load(target)
                entry = {'scenario': scenario['id'], 'path': str(target), 'valid': True,
                         'motion_rows': len(loaded.motion), 'frames': len(loaded.frames['frames']) if loaded.frames else 0,
                         'truncated': loaded.meta.get('truncated', False)}
                if len(runs) > 1:
                    checks = [reproducibility(runs[0], other, tol) for other in runs[1:]]
                    entry['repeat'] = {'runs': len(runs),
                                       'tree_identical': all(c['tree_identical'] for c in checks),
                                       'motion_max_delta_px': max(c['motion_max_delta_px'] for c in checks),
                                       'onset_delta_ms': max(c['onset_delta_ms'] for c in checks),
                                       'input_max_delta_px': max(c['input_max_delta_px'] for c in checks),
                                       'motion_within_tolerance': all(c['motion_within_tolerance'] for c in checks)}
                results.append(entry)
    finally:
        glance.close()
    notes = [{'code': 'frames_local_only',
              'message': 'Native stills were written to frames/ (git-ignored). Publish them as a fidelity-frames release bundle (#73).'}]
    return {'ok': True, 'component': component.id, 'packs': results, 'xap': str(xap), 'xap_sha256': xap_sha256,
            'emulator': {k: status.get(k) for k in ('vm', 'display_width', 'display_height')}, 'notes': notes}
