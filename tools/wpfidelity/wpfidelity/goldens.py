"""Flutter regression goldens (#88).

A regression golden is Flutter's own last approved output for a target. It
answers "did this change alter rendering?". It is separate from the native
reference packs, which answer "does Flutter match Windows Phone?" and are
never updated to make a test pass.

Per component, target and scenario, under tools/wpfidelity/goldens/:

    <component>/<target>/<scenario>/tree.json      numeric, compared exactly (primary)
                                    motion.jsonl   numeric, compared exactly (primary)
                                    strip.png      frame strip: one tile per time, side by side
                                    strip.json     times, crop, per-frame SHA-256, version keys
    GOLDEN_LOG.md                                  every update, with its reason

Goldens always render with the package's Selawik (OFL), so they can live in
git and match on any machine; typography against Segoe WP is the reference
check's job. Frames are compared exactly: #86 showed byte-stable output for
both targets.
"""
from __future__ import annotations

import datetime as _dt
import hashlib
import io
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from . import __version__, pack, pixels
from .components import Component
from .diff import Differ, fmt
from .errors import ToolError
from .findings import Finding

STRIP_SCHEMA = 1
KEY_FIELDS = ('flutter', 'chrome', 'renderer', 'font', 'platform')
AFTER_MS = 500.0      # the "rest after" frame is this long after the last reference sample
EDGE_BAND = 1         # px band around node edges ignored when comparing targets (anti-aliasing)


def golden_root(component: Component) -> Path:
    return component.cfg.path('goldens') / component.id


def strip_times(ref: pack.Pack) -> list[float]:
    """Rest before input, every native sample while anything moves, rest after."""
    moving = set()
    for node, prop in {(r['node'], r['property']) for r in ref.motion}:
        series = sorted((r['t_ms'], r['value']) for r in ref.motion if r['node'] == node and r['property'] == prop)
        for (t0, v0), (t1, v1) in zip(series, series[1:]):
            if v1 != v0:
                moving.update((round(t0, 3), round(t1, 3)))
    last = max([r['t_ms'] for r in ref.motion] + [0.0])
    return [-1.0] + sorted(t for t in moving if t >= 0) + [round(last + AFTER_MS, 3)]


def host_platform() -> str:
    """The host OS. Text metrics depend on it: desktop Skia reads Selawik's Windows
    metrics on Windows but not elsewhere, so goldens are only valid on the OS that
    recorded them (a different OS reports stale, not failing)."""
    import sys
    return 'windows' if sys.platform.startswith('win') else 'macos' if sys.platform == 'darwin' else 'linux'


def _keys(meta: dict) -> dict:
    p = meta['producer']
    keys = {k: p.get(k) for k in KEY_FIELDS if k != 'platform'}
    keys['platform'] = host_platform()
    return keys


def _frame_png(cand: pack.Pack, t: float) -> Path:
    frames = cand.frames['frames'] if cand.frames else []
    if t < 0:
        match = next((f for f in frames if f['t_ms'] < 0), None)
    else:
        match = min((f for f in frames if f['t_ms'] >= 0), key=lambda f: abs(f['t_ms'] - t), default=None)
        if match and abs(match['t_ms'] - t) > 0.01:
            match = None
    if match is None:
        raise ToolError('render_failed', f'{cand.path.name}: no rendered still at t={t} ms')
    return cand.path / match['file']


def build_strip(component: Component, ref: pack.Pack, cand: pack.Pack, times: list[float]):
    """(strip PNG bytes, strip.json dict) for one scenario."""
    from PIL import Image
    root_part = Differ(component, component.tolerances(), None).root_part
    area, _ = pixels.compare_area(ref, cand, root_part, list(component.mapping['instances']))
    crop = (max(0, min(r[0] for r in area)), max(0, min(r[1] for r in area)),
            min(480, max(r[2] for r in area)), min(800, max(r[3] for r in area)))
    tiles, entries = [], []
    for t in times:
        with Image.open(_frame_png(cand, t)) as im:
            tile = im.convert('RGBA').crop(crop)
        tiles.append(tile)
        entries.append({'t_ms': t, 'sha256': hashlib.sha256(tile.tobytes()).hexdigest()})
    w, h = crop[2] - crop[0], crop[3] - crop[1]
    strip = Image.new('RGBA', (w * len(tiles), h))
    for i, tile in enumerate(tiles):
        strip.paste(tile, (i * w, 0))
    buf = io.BytesIO()
    strip.save(buf, format='PNG', optimize=True)
    meta = {'schema_version': STRIP_SCHEMA, 'component': component.id, 'scenario': ref.path.name,
            'target': cand.meta['producer']['target'], 'keys': _keys(cand.meta), 'crop': list(crop),
            'tile': [w, h], 'frames': entries}
    return buf.getvalue(), meta


def render_for_goldens(component: Component, target: str, scenarios: list[str] | None):
    from .commands import render as render_cmd
    refs = component.scenario_dirs(scenarios)
    times = {r.name: strip_times(pack.load(r)) for r in refs}
    fields = render_cmd.render(component, scenarios, target, None, fallback_font=True,
                               extra_still_times={k: [t for t in v if t >= 0] for k, v in times.items()})
    return Path(fields['candidate']), times


def update(component: Component, target: str, scenarios: list[str] | None, reason: str) -> dict:
    if not reason or not reason.strip():
        raise ToolError('usage', 'golden update needs --reason: why the rendering is meant to change')
    _refuse_dirty(component)
    candidate_root, times = render_for_goldens(component, target, scenarios)
    written = []
    for name, ts in times.items():
        ref, cand = pack.load(component.packs_dir / name), pack.load(candidate_root / name)
        png, meta = build_strip(component, ref, cand, ts)
        out = golden_root(component) / target / name
        if out.exists():
            shutil.rmtree(out)
        out.mkdir(parents=True)
        shutil.copyfile(cand.path / 'tree.json', out / 'tree.json')
        shutil.copyfile(cand.path / 'motion.jsonl', out / 'motion.jsonl')
        (out / 'strip.png').write_bytes(png)
        (out / 'strip.json').write_text(pack.dumps(meta), encoding='utf-8', newline='\n')
        written.append({'scenario': name, 'path': str(out), 'frames': len(meta['frames']), 'keys': meta['keys']})
    _log(component, target, reason, written)
    return {'component': component.id, 'target': target, 'updated': written}


def _git(repo: Path, *args) -> str:
    return subprocess.run(['git', *args], cwd=repo, capture_output=True, text=True, timeout=60).stdout


def _refuse_dirty(component: Component):
    repo = component.cfg.repo
    goldens = component.cfg.path('goldens').relative_to(repo).as_posix()
    dirty = [line[3:] for line in _git(repo, 'status', '--porcelain').splitlines()
             if not line.startswith('??') and not line[3:].replace('\\', '/').startswith(goldens)]
    if dirty:
        raise ToolError('usage', 'golden update refuses to run with uncommitted changes outside the golden directory: '
                                 'commit the change the goldens should reflect first.', dirty=dirty[:20])


def _log(component: Component, target: str, reason: str, written: list):
    log = component.cfg.path('goldens') / 'GOLDEN_LOG.md'
    repo = component.cfg.repo
    commit = _git(repo, 'rev-parse', '--short', 'HEAD').strip() or 'unknown'
    keys = written[0]['keys'] if written else {}
    entry = (f'\n## {_dt.date.today().isoformat()} {component.id} ({target})\n\n'
             f'- Reason: {reason.strip()}\n- Commit: {commit}\n'
             f'- Scenarios: {", ".join(w["scenario"] for w in written)}\n'
             f'- Versions: ' + ', '.join(f'{k} {v}' for k, v in keys.items() if v) + f', wpfidelity {__version__}\n')
    if not log.exists():
        log.parent.mkdir(parents=True, exist_ok=True)
        log.write_text('# Regression golden log\n\nEvery `wpfidelity golden update`, newest last. '
                       'Regression goldens are Flutter output, not the native reference.\n', encoding='utf-8')
    with open(log, 'a', encoding='utf-8', newline='\n') as f:
        f.write(entry)


def _finding(component, scenario, target, category, node, prop, expected, actual, message, t_ms=None, delta=None,
             unit='none'):
    return Finding(component=component.id, scenario=scenario, category=category, node=node, property=prop,
                   expected=expected, actual=actual, delta=delta, unit=unit, tolerance=0.0 if delta is not None else None,
                   source=f'golden:{component.id}/{target}/{scenario}', message=message, t_ms=t_ms, kind='golden',
                   target=target)


def check(component: Component, target: str, scenarios: list[str] | None) -> dict:
    """Compare a fresh render with the stored goldens. Returns fields with findings, stale and missing lists."""
    refs = component.scenario_dirs(scenarios)
    missing = [r.name for r in refs if not (golden_root(component) / target / r.name / 'strip.json').is_file()]
    if missing:
        raise ToolError('golden_missing', f'No {target} goldens for {missing}; run `wpfidelity golden update '
                                          f'{component.id} --target {target} --reason "..."`.', missing=missing)
    candidate_root, times = render_for_goldens(component, target, scenarios)
    findings, stale, compared = [], [], []
    for name, ts in times.items():
        gdir = golden_root(component) / target / name
        stored = json.loads((gdir / 'strip.json').read_text(encoding='utf-8'))
        ref, cand = pack.load(component.packs_dir / name), pack.load(candidate_root / name)
        if stored['keys'] != _keys(cand.meta):
            stale.append({'scenario': name, 'golden': stored['keys'], 'current': _keys(cand.meta)})
            continue
        findings += _numeric(component, target, name, gdir, cand)
        png, meta = build_strip(component, ref, cand, ts)
        findings += _frames(component, target, name, stored, meta, gdir, png, ref)
        compared.append(name)
    return {'component': component.id, 'target': target, 'candidate': str(candidate_root), 'scenarios': compared,
            'stale': stale, 'findings': findings}


def _numeric(component, target, scenario, gdir: Path, cand: pack.Pack) -> list:
    out = []
    old_rows = pack.read_jsonl(gdir / 'motion.jsonl')
    new_rows = cand.motion
    old = {(r['t_ms'], r['node'], r['property']): r['value'] for r in old_rows}
    new = {(r['t_ms'], r['node'], r['property']): r['value'] for r in new_rows}
    by_series = {}
    for key in sorted(set(old) | set(new)):
        if old.get(key) != new.get(key):
            by_series.setdefault((key[1], key[2]), []).append((key[0], old.get(key), new.get(key)))
    for (node, prop), diffs in sorted(by_series.items()):
        worst = max(diffs, key=lambda d: abs((d[2] or 0) - (d[1] or 0)) if isinstance(d[1], (int, float)) and isinstance(d[2], (int, float)) else 1e9)
        t, a, b = worst
        delta = (b - a) if isinstance(a, (int, float)) and isinstance(b, (int, float)) else None
        out.append(_finding(component, scenario, target, 'motion', node, prop, a, b,
                            f'{node}.{prop} changed at {len(diffs)} sample(s); worst at t={fmt(t)}ms: golden {fmt(a)} now {fmt(b)}',
                            t_ms=t, delta=delta, unit='px'))
    old_tree = {n['id']: n for n in pack.read_json(gdir / 'tree.json')['nodes']}
    new_tree = cand.nodes
    for node_id in sorted(set(old_tree) | set(new_tree)):
        a, b = old_tree.get(node_id), new_tree.get(node_id)
        if a == b:
            continue
        fields = sorted(k for k in set(a or {}) | set(b or {}) if (a or {}).get(k) != (b or {}).get(k))
        out.append(_finding(component, scenario, target, 'structure' if a is None or b is None else 'geometry', node_id,
                            ','.join(fields), None if a is None else {k: a.get(k) for k in fields},
                            None if b is None else {k: b.get(k) for k in fields},
                            f'{node_id} rest tree changed: {", ".join(fields)}'))
    return out


def _frames(component, target, scenario, stored, meta, gdir, png, ref) -> list:
    from PIL import Image, ImageChops
    out = []
    w, h = stored['tile']
    old_strip = Image.open(gdir / 'strip.png').convert('RGBA')
    new_strip = Image.open(io.BytesIO(png)).convert('RGBA')
    old_frames = {f['t_ms']: (i, f['sha256']) for i, f in enumerate(stored['frames'])}
    for i, f in enumerate(meta['frames']):
        if f['t_ms'] not in old_frames:
            out.append(_finding(component, scenario, target, 'pixels', 'page', 'frame', None, f['t_ms'],
                                f'new strip frame at t={fmt(f["t_ms"])}ms has no golden', t_ms=f['t_ms']))
            continue
        j, digest = old_frames[f['t_ms']]
        if digest == f['sha256'] and stored['crop'] == meta['crop']:
            continue
        a = old_strip.crop((j * w, 0, (j + 1) * w, h))
        b = new_strip.crop((i * meta['tile'][0], 0, (i + 1) * meta['tile'][0], meta['tile'][1])).resize((w, h))
        mask = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v else 0)
        box = mask.getbbox()
        count = mask.histogram()[255]
        cx, cy = stored['crop'][0], stored['crop'][1]
        bbox = (box[0] + cx, box[1] + cy, box[2] + cx, box[3] + cy) if box else None
        node = pixels._nearest_node(bbox, ref.nodes, Differ(component, component.tolerances(), None).root_part) if bbox else 'page'
        out.append(_finding(component, scenario, target, 'pixels', node or 'page', 'frame', 0, count,
                            f'frame at t={fmt(f["t_ms"])}ms differs from the golden: {count} px in {list(bbox) if bbox else "?"} near {node}',
                            t_ms=f['t_ms'], delta=float(count), unit='pixels'))
    return out


def _translate_at(p: pack.Pack, node: str, t: float) -> float:
    """translate_x of `node` at time t, relative to rest.

    A part with no motion series of its own moves with the moving part of the
    same instance whose rest bounds contain its centre (the thumb centre
    moves with the thumb).
    """
    if t < 0:
        return 0.0
    owner = node
    if not any(r['node'] == node and r['property'] == 'translate_x' for r in p.motion):
        n = p.nodes.get(node)
        owner = None
        if n:
            cx, cy = n['bounds'][0] + n['bounds'][2] / 2, n['bounds'][1] + n['bounds'][3] / 2
            instance = node.split('.', 1)[0]
            for m in p.nodes.values():
                x, y, w, h = m['bounds']
                if m['id'] != node and m['id'].startswith(instance + '.') and x <= cx <= x + w and y <= cy <= y + h                         and any(r['node'] == m['id'] and r['property'] == 'translate_x' for r in p.motion):
                    owner = m['id']
                    break
    if owner is None:
        return 0.0
    rows = [(r['t_ms'], r['value']) for r in p.motion if r['node'] == owner and r['property'] == 'translate_x']
    rest = (p.nodes.get(owner, {}).get('transform') or {}).get('translate_x', 0.0)
    return min(rows, key=lambda r: abs(r[0] - t))[1] - rest


def _without_baselines(tree: dict) -> dict:
    nodes = []
    for n in tree['nodes']:
        n = dict(n)
        if 'text' in n:
            n['text'] = {k: v for k, v in n['text'].items() if k != 'baseline'}
        nodes.append(n)
    return dict(tree, nodes=nodes)


def cross_target(component: Component, tester_root: Path, chrome_root: Path, scenarios: list[str]) -> tuple[list, list]:
    """tester and chrome must agree exactly on numeric data, and on pixels outside text and node edges.

    One known, explained exception: with the Selawik fallback the two engines
    read different vertical metrics (Selawik's hhea ascent is 2027/2048, its
    Windows ascent 2210/2048; desktop Skia uses the latter, CanvasKit the
    former), so text baselines differ by about 0.5 px. Segoe WP's tables agree
    and its trees are byte-identical (#87). Baseline differences under the
    fallback font are reported as a note, not a finding.
    Returns (findings, notes).
    """
    from PIL import Image, ImageChops, ImageDraw
    out, notes = [], []
    root_part = Differ(component, component.tolerances(), None).root_part
    for name in scenarios:
        a, b = pack.load(tester_root / name), pack.load(chrome_root / name)
        if (a.path / 'motion.jsonl').read_bytes() != (b.path / 'motion.jsonl').read_bytes():
            out.append(_finding(component, name, 'all', 'structure', 'page', 'motion.jsonl', 'tester', 'chrome',
                                'motion.jsonl differs between the tester and chrome targets'))
        fallback = a.meta['producer'].get('font') != 'segoe-wp'
        ta, tb = a.tree, b.tree
        if fallback:
            deltas = [abs(x['text']['baseline'] - y['text']['baseline']) for x in ta['nodes'] for y in tb['nodes']
                      if x['id'] == y['id'] and 'text' in x and 'text' in y and x['text'].get('baseline') is not None]
            if deltas and max(deltas) > 0:
                notes.append({'code': 'fallback_baselines', 'message':
                              f'{name}: text baselines differ by up to {max(deltas):.2f} px between targets with the Selawik '
                              f'fallback (engines read different vertical metrics; see goldens.cross_target).'})
            ta, tb = _without_baselines(ta), _without_baselines(tb)
        if ta != tb:
            out.append(_finding(component, name, 'all', 'structure', 'page', 'tree.json', 'tester', 'chrome',
                                'tree.json differs between the tester and chrome targets'))
        area, _ = pixels.compare_area(a, b, root_part, list(component.mapping['instances']))
        for t, pa, pb in pixels.match_stills(a, b):
            ia, ib = Image.open(pa).convert('RGB'), Image.open(pb).convert('RGB')
            mask = Image.new('L', ia.size, 0)
            draw = ImageDraw.Draw(mask)
            for r in area:
                draw.rectangle([r[0], r[1], r[2] - 1, r[3] - 1], fill=255)
            for n in list(a.nodes.values()) + list(b.nodes.values()):
                x, y, w, h = n['bounds']
                # Mask edges where the node is at this frame's time, not at rest:
                # moving parts sit at fractional positions with anti-aliased edges.
                x += _translate_at(a, n['id'], t)
                if 'text' in n:
                    lb = n['text'].get('line_bounds') or n['bounds']
                    draw.rectangle([lb[0] - 2, lb[1] - 2, lb[0] + lb[2] + 2, lb[1] + lb[3] + 2], fill=0)
                for edge in ((x, y, x + w, y), (x, y + h, x + w, y + h), (x, y, x, y + h), (x + w, y, x + w, y + h)):
                    draw.rectangle([edge[0] - EDGE_BAND, edge[1] - EDGE_BAND, edge[2] + EDGE_BAND, edge[3] + EDGE_BAND], fill=0)
            diff = ImageChops.multiply(ImageChops.difference(ia, ib).convert('L').point(lambda v: 255 if v else 0), mask)
            count = diff.histogram()[255]
            if count:
                out.append(_finding(component, name, 'all', 'pixels', 'page', 'frame', 0, count,
                                    f'tester and chrome differ by {count} px outside text and edges at t={fmt(t)}ms '
                                    f'in {list(diff.getbbox())}', t_ms=t, delta=float(count), unit='pixels'))
    return out, notes
