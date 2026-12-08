"""Convert a native probe export (FidelityProbe.cs) into a reference pack (#74)."""
from __future__ import annotations

import csv
import hashlib
import json
import re
import shutil
import tempfile
from pathlib import Path

from . import __version__, pack
from .components import Component
from .errors import ToolError

PROBE_FILES = ('probe_tree_initial.json', 'probe_tree_final.json', 'probe_ticks.csv', 'probe_values.csv',
               'probe_inputs.csv', 'probe_events.csv', 'probe_platform.json')
FONT_WEIGHTS = {'Thin': 100, 'ExtraLight': 200, 'Light': 300, 'SemiLight': 350, 'Normal': 400, 'Medium': 500,
                'SemiBold': 600, 'Bold': 700, 'ExtraBold': 800, 'Black': 900, 'ExtraBlack': 950}
WINDOW_BEFORE_MS = 50.0   # motion rows start this long before the first touch-down
WINDOW_AFTER_MS = 150.0   # ...and end this long after the last change or input
MOTION_PROPERTIES = ('translate_x', 'translate_y', 'scale_x', 'scale_y', 'rotate', 'opacity')
SOURCE_EXCLUDE = {'bin', 'obj', 'packages'}


def find_export(directory: Path) -> Path:
    """The folder holding probe_*.files inside an ISETool export."""
    directory = Path(directory)
    for candidate in [directory, *sorted(p for p in directory.rglob('*') if p.is_dir())]:
        if (candidate / 'probe_platform.json').is_file():
            return candidate
    raise ToolError('pack_invalid', f'No probe export (probe_platform.json) under {directory}', path=str(directory))


# Linked files are hashed by content (below), so where a project file says they live is a
# location, not source. Hash every such reference with the spelling the first packs were
# captured with, so moving the fixture or the probe never marks packs stale.
_LINK_INCLUDE = re.compile(rb'Include="[^"]*?([^"\\/]+\.cs)"')


def _source_bytes(path: Path) -> bytes:
    """Text in the form the packs were first hashed from (a Windows checkout: CRLF), so a
    Linux checkout, an eol attribute or a move to a path with other attributes hashes alike."""
    data = path.read_bytes()
    if b'\0' in data:   # binary (images): exact bytes
        return data
    return data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')


def _file_sha256(path: Path, linked_names: set[bytes]) -> str:
    data = _source_bytes(path)
    if path.suffix == '.csproj':
        data = _LINK_INCLUDE.sub(lambda m: b'Include="..\\wpfidelity\\native\\' + m.group(1) + b'"'
                                 if m.group(1) in linked_names else m.group(0), data)
    return hashlib.sha256(data).hexdigest()


def fixture_source_sha256(fixture: Path, linked: list[Path]) -> str:
    """Stable hash of a fixture's source: every file except build outputs, plus linked files.

    Line endings and project references to linked files are hashed in one canonical form,
    so the checkout's OS, moving the fixture, or moving the probe does not change the hash."""
    digest = hashlib.sha256()
    names = {f.name.encode() for f in linked}
    files = [f for f in sorted(fixture.rglob('*')) if f.is_file()
             and not SOURCE_EXCLUDE.intersection(f.relative_to(fixture).parts)]
    for f in files:
        digest.update(f.relative_to(fixture).as_posix().encode() + b'\0' + _file_sha256(f, names).encode() + b'\n')
    for f in linked:
        digest.update(b'linked/' + f.name.encode() + b'\0' + hashlib.sha256(_source_bytes(f)).hexdigest().encode() + b'\n')
    return digest.hexdigest()


def _rows(path: Path) -> list[dict]:
    with open(path, newline='', encoding='utf-8-sig') as f:
        return list(csv.DictReader(f))


def _native_key(component: Component, instance: str, part: str) -> str:
    native_instance = component.mapping['instances'][instance]['native']
    native_part = component.mapping['parts'][part]['native']
    return f'{native_instance}/{native_instance if native_part == "." else native_part}'


def _node(component: Component, instance: str, part: str, entry: dict, tree_by_owner: dict) -> dict:
    checks = component.mapping['parts'][part]['checks']
    node = {'id': f'{instance}.{part}', 'native': entry['key'], 'type': entry['type'], 'bounds': entry['bounds'],
            'opacity': entry['effective_opacity'], 'visible': entry['visible']}
    transform = entry.get('transform') or {}
    if any(transform.get(k, d) != d for k, d in (('translate_x', 0), ('translate_y', 0), ('scale_x', 1), ('scale_y', 1), ('rotate', 0))) \
            or component.mapping['parts'][part].get('motion'):
        node['transform'] = transform
    for field in ('fill', 'background'):
        if field in checks and entry.get(field) is not None and entry[field].startswith('#'):
            node[field] = entry[field]
    if 'border' in checks and entry.get('border') and entry['border']['color'] and entry['border']['color'].startswith('#'):
        node['border'] = entry['border']
    if 'text' in checks:
        text_entry = next((t for t in tree_by_owner.get(entry['key'], []) if t.get('text')), None)
        if text_entry:
            raw = text_entry['text']
            node['text'] = {'content': raw['content'] or '', 'font_family': raw['font_family'] or '',
                            'font_size': raw['font_size'], 'font_weight': FONT_WEIGHTS.get(raw['font_weight'], 400),
                            'foreground': raw['foreground'], 'baseline': raw['baseline'],
                            'line_bounds': text_entry['bounds']}
    return node


def tree_from_probe(component: Component, probe_tree: list[dict]) -> dict:
    by_key = {}
    for entry in probe_tree:
        by_key.setdefault(entry['key'], entry)
    by_owner = {}
    for entry in probe_tree:
        by_owner.setdefault(entry['owner'], []).append(entry)
    nodes, used = [], set()
    for instance in component.mapping['instances']:
        for part in component.mapping['parts']:
            key = _native_key(component, instance, part)
            if key in by_key:
                nodes.append(_node(component, instance, part, by_key[key], by_owner))
                used.add(key)
    unmapped = [{'native': e['key'], 'type': e['type'], 'bounds': e['bounds']}
                for e in probe_tree if e['key'] not in used and '~' not in e['key'] and not e['key'].startswith('page/')]
    return {'schema_version': 1, 'nodes': nodes, 'unmapped': unmapped}


def convert(export: Path, component: Component, scenario: str, out: Path, *,
            xap_sha256: str | None = None, frames: dict | None = None) -> dict:
    """Write a reference pack for `scenario` into `out` and return pack.json."""
    if component.kind != 'probe':
        raise ToolError('usage', f'{component.id} is a {component.kind} component: it has no in-app probe, so there is '
                                 f'no probe export to convert. Its references are tracked from frames (tracked_pack).')
    export = find_export(export)
    missing = [name for name in PROBE_FILES if not (export / name).is_file()]
    if missing:
        raise ToolError('pack_invalid', f'Probe export is missing {missing}', path=str(export))
    platform = json.loads((export / 'probe_platform.json').read_text(encoding='utf-8-sig'))
    initial = json.loads((export / 'probe_tree_initial.json').read_text(encoding='utf-8-sig'))
    raw_inputs = _rows(export / 'probe_inputs.csv')
    downs = [r for r in raw_inputs if r['event'] == 'down']
    if not downs:
        raise ToolError('pack_invalid', 'Probe export has no touch-down; the scenario did not reach the page.', path=str(export))
    t_down = float(downs[0]['t_ms'])
    # Silverlight handles the promoted mouse events before Touch.FrameReported reports the touch
    # (#114, #113): a Slider has already moved ~2 ms before its touch-down row. Probe v2 marks when
    # the page first received input by any route (input_started). That is the physical press, so it
    # is t = 0; the touch rows are shifted back by the measured delivery lag, keeping the first
    # touch-down at t = 0. v1 exports have no mark: t = 0 is the touch-down as reported.
    started = next((float(e['t_ms']) for e in _rows(export / 'probe_events.csv') if e['name'] == 'input_started'), None)
    lag = t_down - started if started is not None and started < t_down else 0.0
    t0 = t_down - lag

    inputs = [{'t_ms': float(r['t_ms']) - t_down, 'event': r['event'], 'pointer': int(r['pointer']),
               'x': float(r['x']), 'y': float(r['y'])} for r in raw_inputs if r['event'] in ('down', 'move', 'up', 'cancel')]

    tree = tree_from_probe(component, initial)
    node_ids = {n['id'] for n in tree['nodes']}

    # Motion: step-hold every tracked series from its value at the first touch-down,
    # sampled at every rendering tick inside the window.
    series = {}  # (node_id, prop) -> current value
    native_to_node = {}
    for instance in component.mapping['instances']:
        for part, spec in component.mapping['parts'].items():
            node_id = f'{instance}.{part}'
            if node_id not in node_ids:
                continue
            key = _native_key(component, instance, part)
            native_to_node[key] = node_id
            entry = next(e for e in initial if e['key'] == key)
            for prop in spec.get('motion', []):
                if prop == 'opacity':
                    series[(node_id, prop)] = entry['opacity']
                elif prop in MOTION_PROPERTIES:
                    series[(node_id, prop)] = entry['transform'][prop]
    # Probe v2 (#114) takes the rest tree on the last rendering tick before the page saw any
    # input, and Silverlight delivers press events before the touch-down. A press-reactive
    # control (Slider) therefore changes a few ms before t = 0: keep every change after the
    # snapshot. v1 snapshots at the touch-down itself.
    snapshot_ms = platform.get('initial_tree_ms')
    rest_t = float(snapshot_ms) - t0 if snapshot_ms is not None else 0.0
    changes = []
    for r in _rows(export / 'probe_values.csv'):
        t = float(r['t_ms']) - t0
        node_id = native_to_node.get(r['key'])
        stale = t <= rest_t if snapshot_ms is not None else t < 0
        if stale or node_id is None or (node_id, r['property']) not in series:
            continue
        changes.append((t, node_id, r['property'], float(r['value'])))
    changes.sort(key=lambda c: c[0])
    ticks = [float(r['t_ms']) - t0 for r in _rows(export / 'probe_ticks.csv')]
    last_event = max([c[0] for c in changes] + [i['t_ms'] for i in inputs] + [0.0])
    window = [t for t in ticks if -WINDOW_BEFORE_MS <= t <= last_event + WINDOW_AFTER_MS]
    motion, i = [], 0
    for t in window:
        while i < len(changes) and changes[i][0] <= t + 1e-9:
            _, node_id, prop, value = changes[i]
            series[(node_id, prop)] = value
            i += 1
        for (node_id, prop), value in sorted(series.items()):
            motion.append({'t_ms': t, 'node': node_id, 'property': prop, 'value': value, 'source': 'measured'})

    fixture = component.cfg.repo / component.meta['fixture']
    probe_source = component.cfg.repo / 'tools' / 'wpfidelity' / 'native' / 'FidelityProbe.cs'
    spec_file = component.spec_path
    viewport = platform['viewport']
    meta = {
        'schema_version': pack.PACK_SCHEMA_VERSION,
        'kind': 'reference',
        'component': component.id,
        'scenario': scenario,
        'viewport': {'width': viewport[0], 'height': viewport[1], 'device_pixel_ratio': 1},
        'theme': platform['theme'],
        'accent': platform['accent'],
        'clock': {'origin': 'first_touch_down',
                  'note': ('guest Stopwatch, rebased to the first touch-down' if not lag else
                           f'guest Stopwatch, rebased to the first input the page received; touch rows '
                           f'shifted back by the measured {lag:.3f} ms Touch.FrameReported delivery lag')},
        'producer': {'tool': 'wpfidelity', 'tool_version': __version__, 'platform': 'wp8.1-emulator-wvga',
                     'os': platform['os'], 'toolkit': platform.get('toolkit') or 'none',
                     'fixture': component.meta['fixture'],
                     'fixture_source_sha256': fixture_source_sha256(fixture, [probe_source]),
                     'probe_version': platform['probe_version']},
        'truncated': bool(platform['truncated']),
        'spec_sha256': pack.sha256_file(spec_file) if spec_file.is_file() else None,
    }
    if xap_sha256:
        meta['producer']['xap_sha256'] = xap_sha256
    platform_text = pack.dumps(platform)
    return pack.write(out, meta, tree, motion, inputs, frames, extra_files={'platform.json': platform_text})


def tracked_pack(component: Component, scenario: str, out: Path, *, origin: str, platform: str, tree: dict,
                 motion: list[dict], frames: dict, inputs: list[dict] | None = None, theme: str = 'dark',
                 accent: str | None = None, clock_note: str = '', tool: str = 'wpfidelity', os_version: str | None = None,
                 viewport: tuple[int, int] = (480, 800), truncated: bool = False) -> dict:
    """Write a tracked reference pack (`producer.method` "tracked", W0c) for a shell component and return pack.json.

    Rest geometry (`tree`) and motion rows are measured from captured frames, so there is no probe,
    fixture or source spec to name. `motion` rows must be `source: "tracked"` with `uncertainty_ms` and
    `uncertainty` (schema/README.md); `origin` is `injection` (host input injection time, `inputs` start
    with a down at t=0) or `pixel_onset` (first captured frame with motion; usually no inputs).
    The pack is validated after writing; an invalid one is a `pack_invalid` error.
    """
    if component.kind != 'shell':
        raise ToolError('usage', f'{component.id} is a {component.kind} component: only shell components have tracked '
                                 f'references (component.toml kind = "shell").')
    if origin not in pack.TRACKED_ORIGINS:
        raise ToolError('usage', f'a tracked pack uses origin {" or ".join(pack.TRACKED_ORIGINS)}, not {origin!r}')
    producer = {'tool': tool, 'tool_version': __version__, 'method': 'tracked', 'platform': platform}
    if os_version:
        producer['os'] = os_version
    meta = {
        'schema_version': pack.PACK_SCHEMA_VERSION, 'kind': 'reference', 'component': component.id, 'scenario': scenario,
        'viewport': {'width': viewport[0], 'height': viewport[1], 'device_pixel_ratio': 1}, 'theme': theme,
        'accent': accent, 'clock': {'origin': origin, 'note': clock_note}, 'producer': producer,
        'truncated': truncated, 'spec_sha256': None,
    }
    out = Path(out)
    if out.exists():
        raise ToolError('usage', f'{out} already exists; tracked_pack never overwrites.', path=str(out))
    out.parent.mkdir(parents=True, exist_ok=True)
    staging = Path(tempfile.mkdtemp(prefix='.tracked-', dir=out.parent))
    try:
        stage = staging / scenario   # validation wants the directory named after the scenario
        written = pack.write(stage, meta, tree, motion, inputs or [], frames)
        problems, _ = pack.validate(stage)
        if problems:
            raise ToolError('pack_invalid', f'Tracked pack for {scenario} is invalid; nothing was written to {out}',
                            problems=[str(p) for p in problems])
        shutil.move(str(stage), str(out))
    finally:
        shutil.rmtree(staging, ignore_errors=True)
    return written
