"""track: fit a parametric motion model to tracked edge positions in screen captures (#128).

    wpfidelity track fit FRAMES_DIR [--spec SPEC] [--family NAME ...]
    wpfidelity track synth --out DIR [--kind K] [--profile P] [--seed N] [--repeats N]
    wpfidelity track gate1 [--seeds 1-10] [--kind K] [--profile P] [--jobs N]

See wpfidelity/track.py for the model and CONTRACT.md for the output.
"""
from __future__ import annotations

import json
import os
from pathlib import Path

from ..errors import ToolError

HELP = ('Shell motion tracker: fit duration, easing and perspective to tile edges in captured frames '
        '(fit), write synthetic gate-1 captures (synth), or run validation gate 1 (gate1).')
REPORTS_ELAPSED = True
ACTIONS = ('fit', 'synth', 'gate1')


def configure(parser):
    parser.add_argument('action', choices=ACTIONS)
    parser.add_argument('frames_dir', nargs='?', help='fit: directory with frames.json (and spec.json)')
    parser.add_argument('--spec', help='fit: track spec JSON (default FRAMES_DIR/spec.json)')
    parser.add_argument('--family', action='append', metavar='NAME',
                        help='fit: candidate easing family (repeatable), e.g. ExponentialEase/EaseOut, linear, cubic-bezier')
    parser.add_argument('--out', help='synth: output directory (must not exist)')
    parser.add_argument('--kind', choices=('flip', 'slide', 'all'), default='all', help='synth/gate1: motion kind')
    parser.add_argument('--profile', default='all',
                        help='synth/gate1: capture profile emulator, lumia, lumia-box or all (default all; gate1 '
                             'default: emulator and lumia)')
    parser.add_argument('--seed', type=int, default=1, help='synth: random seed (default 1)')
    parser.add_argument('--repeats', type=int, default=5, help='synth: repeats per capture (default 5)')
    parser.add_argument('--seeds', default='1-3', help='gate1: seeds, e.g. 1-10 or 1,4,7 (default 1-3)')
    parser.add_argument('--jobs', type=int, default=0, help='gate1: worker processes (default: CPU count, max 8)')


def _seeds(text: str) -> list[int]:
    out = []
    try:
        for part in text.split(','):
            if '-' in part:
                a, b = part.split('-')
                out += list(range(int(a), int(b) + 1))
            elif part.strip():
                out.append(int(part))
    except ValueError as exc:
        raise ToolError('usage', f'Bad --seeds {text!r}: use 1-10 or 1,4,7.') from exc
    if not out:
        raise ToolError('usage', '--seeds is empty.')
    return out


def _kinds(args):
    return ('flip', 'slide') if args.kind == 'all' else (args.kind,)


def _profiles(args, default):
    from .. import track_synth
    if args.profile == 'all':
        return default
    names = tuple(p.strip() for p in args.profile.split(','))
    for n in names:
        if n not in track_synth.PROFILES:
            raise ToolError('usage', f'Unknown profile {n!r}.', known=sorted(track_synth.PROFILES))
    return names


def load_frames(frames_dir: Path):
    """Frames from FRAMES_DIR/frames.json: {"frames": [{"file", "t_ms", "repeat"}]} (paths relative to the dir)."""
    from .. import track
    manifest = frames_dir / 'frames.json'
    if not manifest.is_file():
        raise ToolError('usage', f'No frames.json in {frames_dir}.', path=str(frames_dir))
    try:
        rows = json.loads(manifest.read_text(encoding='utf-8'))['frames']
        frames = [track.Frame(t_ms=float(r['t_ms']), repeat=str(r['repeat']), path=str(frames_dir / r['file']))
                  for r in rows]
    except (ValueError, KeyError, TypeError) as exc:
        raise ToolError('config_invalid', f'Bad frames.json: {exc}', path=str(manifest)) from exc
    return frames


def _fit(args):
    from .. import track
    if not args.frames_dir:
        raise ToolError('usage', 'track fit needs FRAMES_DIR.')
    frames_dir = Path(args.frames_dir)
    if not frames_dir.is_dir():
        raise ToolError('usage', f'Frames directory {frames_dir} does not exist.', path=str(frames_dir))
    spec_path = Path(args.spec) if args.spec else frames_dir / 'spec.json'
    if not spec_path.is_file():
        raise ToolError('usage', f'Track spec {spec_path} not found (give --spec).', path=str(spec_path))
    try:
        spec_obj = json.loads(spec_path.read_text(encoding='utf-8'))
    except ValueError as exc:
        raise ToolError('config_invalid', f'Bad track spec JSON: {exc}', path=str(spec_path)) from exc
    if args.family:
        spec_obj = dict(spec_obj, families=args.family)
    spec = track.TrackSpec.from_json(spec_obj)
    frames = load_frames(frames_dir)
    obs, info = track.observe(frames, spec)
    report = track.public(track.fit_track(obs, spec, info=info))
    notes = report.pop('notes')
    return {'ok': report['acceptance']['passed'], 'action': 'fit', 'frames_dir': str(frames_dir.resolve()),
            'spec': str(spec_path.resolve()), **report, 'notes': notes}


def _synth(args):
    from .. import track_synth
    if not args.out:
        raise ToolError('usage', 'track synth needs --out DIR.')
    out = Path(args.out)
    if out.exists():
        raise ToolError('usage', f'--out {out} already exists; synth never overwrites.', path=str(out))
    if args.repeats < 3:
        raise ToolError('usage', '--repeats must be at least 3 (r03 is held out).')
    renderer = track_synth.Renderer(8, mode='art')
    sets = []
    for kind in _kinds(args):
        for profile in _profiles(args, tuple(track_synth.PROFILES)):
            frames, truth, spec = track_synth.synth_capture(kind, profile, args.seed, repeats=args.repeats,
                                                            renderer=renderer, full_frame=True)
            sets.append(dict(track_synth.write_capture(out / f'{kind}-{profile}', frames, truth, spec),
                             kind=kind, profile=profile))
    return {'ok': True, 'action': 'synth', 'out': str(out.resolve()), 'sets': sets,
            'notes': [{'code': 'synthetic', 'message': 'Pillow-synthetic marker-art captures with exact truth '
                                                      '(truth.json); fit each with `track fit DIR`.'}]}


def _case(job):
    from .. import track_synth
    kind, profile, seed = job
    c = track_synth.gate1_case(kind, profile, seed)
    c.pop('_report')
    return c


def _gate1(args):
    from .. import track_synth
    seeds = _seeds(args.seeds)
    kinds = _kinds(args)
    profiles = _profiles(args, ('emulator', 'lumia'))
    jobs = [(k, p, s) for k in kinds for p in profiles for s in seeds]
    workers = args.jobs or min(8, os.cpu_count() or 1)
    if workers > 1 and len(jobs) > 1:
        from concurrent.futures import ProcessPoolExecutor
        with ProcessPoolExecutor(max_workers=workers) as pool:
            cases = list(pool.map(_case, jobs))
    else:
        cases = [_case(j) for j in jobs]
    result = track_synth.summarise_gate1(cases, kinds, profiles)
    return {'ok': result['passed'], 'action': 'gate1', **result,
            'notes': [{'code': 'pillow_synthetic',
                       'message': 'Gate 1 here uses Pillow renders of the marker art, not Flutter renders, and shares '
                                  'the projection code with the fitter: it validates the feature extractor and the '
                                  'fitter, not the projection convention. Gate 2 (native calibration page) decides '
                                  'that; no shell number is accepted before gate 2.'}]}


def run(args):
    from .. import track
    track._require_pillow()
    if args.action == 'fit':
        return _fit(args)
    if args.action == 'synth':
        return _synth(args)
    return _gate1(args)
