"""Reference and candidate packs: canonical writing and validation (schema/README.md)."""
from __future__ import annotations

import hashlib
import json
import math
from dataclasses import dataclass
from pathlib import Path

from . import schema

PACK_SCHEMA_VERSION = 1
FLOAT_DECIMALS = 4
REQUIRED_FILES = ('tree.json', 'motion.jsonl', 'inputs.jsonl')
OPTIONAL_FILES = ('frames.json', 'platform.json', 'notes.md')
# Clock origins a host can observe from captured frames; only tracked references use them.
TRACKED_ORIGINS = ('injection', 'pixel_onset')
UNCERTAINTY_FIELDS = ('uncertainty_ms', 'uncertainty')


@dataclass
class Problem:
    file: str
    path: str
    message: str
    line: int | None = None

    def to_json(self) -> dict:
        out = {'file': self.file, 'path': self.path, 'message': self.message}
        if self.line is not None:
            out['line'] = self.line
        return out

    def __str__(self):
        where = f'{self.file}:{self.line}' if self.line is not None else self.file
        return f'{where} {self.path}: {self.message}'


# ---- canonical form -----------------------------------------------------------

def canonical(value):
    """Round floats to FLOAT_DECIMALS and normalise -0.0, recursively."""
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ValueError('non-finite number in pack data')
        value = round(value, FLOAT_DECIMALS)
        return 0.0 if value == 0 else value
    if isinstance(value, dict):
        return {k: canonical(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [canonical(v) for v in value]
    return value


def dumps(value) -> str:
    return json.dumps(canonical(value), indent=2, ensure_ascii=False, allow_nan=False) + '\n'


def dumps_line(value) -> str:
    return json.dumps(canonical(value), separators=(',', ':'), ensure_ascii=False, allow_nan=False)


def sha256_file(path: Path) -> str:
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def write(directory: Path, meta: dict, tree: dict, motion: list[dict], inputs: list[dict],
          frames: dict | None = None, extra_files: dict[str, str] | None = None) -> dict:
    """Write a pack. `meta` is pack.json without `files`; hashes are filled in.

    Motion rows are sorted by (t_ms, node, property); input rows by t_ms.
    Returns the final pack.json object.
    """
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    texts = {
        'tree.json': dumps(tree),
        'motion.jsonl': ''.join(dumps_line(r) + '\n' for r in sorted(motion, key=lambda r: (r['t_ms'], r['node'], r['property']))),
        'inputs.jsonl': ''.join(dumps_line(r) + '\n' for r in sorted(inputs, key=lambda r: r['t_ms'])),
    }
    if frames is not None:
        texts['frames.json'] = dumps(frames)
    texts.update(extra_files or {})
    files = {}
    for name, text in texts.items():
        (directory / name).write_text(text, encoding='utf-8', newline='\n')
        files[name] = sha256_text(text)
    for frame in (frames or {}).get('frames', []):
        files[frame['file']] = frame['sha256']
    pack = dict(meta, files=dict(sorted(files.items())))
    (directory / 'pack.json').write_text(dumps(pack), encoding='utf-8', newline='\n')
    return pack


# ---- reading ----------------------------------------------------------------

def read_json(path: Path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def read_jsonl(path: Path) -> list[dict]:
    rows = []
    for line in Path(path).read_text(encoding='utf-8').splitlines():
        if line.strip():
            rows.append(json.loads(line))
    return rows


@dataclass
class Pack:
    path: Path
    meta: dict
    tree: dict
    motion: list[dict]
    inputs: list[dict]
    frames: dict | None

    @property
    def nodes(self) -> dict:
        return {n['id']: n for n in self.tree['nodes']}

    def frame_path(self, frame: dict) -> Path:
        return self.path / frame['file']

    def frames_available(self) -> bool:
        return bool(self.frames and self.frames['frames']) and all(self.frame_path(f).is_file() for f in self.frames['frames'])


def load(directory: Path) -> Pack:
    """Load a pack that has already passed validate()."""
    directory = Path(directory)
    frames_file = directory / 'frames.json'
    return Pack(path=directory, meta=read_json(directory / 'pack.json'), tree=read_json(directory / 'tree.json'),
                motion=read_jsonl(directory / 'motion.jsonl'), inputs=read_jsonl(directory / 'inputs.jsonl'),
                frames=read_json(frames_file) if frames_file.is_file() else None)


# ---- validation ---------------------------------------------------------------

def validate(directory: Path) -> tuple[list[Problem], list[dict]]:
    """Validate a pack directory. Returns (problems, notes). No problems means valid.

    Frames listed in frames.json but absent on disk are a note
    (`frames_unavailable`), not a problem: frames live in a release bundle.
    """
    directory = Path(directory)
    problems: list[Problem] = []
    notes: list[dict] = []

    def add(file, path, message, line=None):
        problems.append(Problem(file, path, message, line))

    if not (directory / 'pack.json').is_file():
        return [Problem('pack.json', '$', 'missing')], notes
    try:
        meta = read_json(directory / 'pack.json')
    except json.JSONDecodeError as exc:
        return [Problem('pack.json', '$', f'invalid JSON: {exc}')], notes
    for p, m in schema.check(meta, 'pack'):
        add('pack.json', p, m)
    if problems:
        return problems, notes

    tracked = meta['producer'].get('method') == 'tracked'
    origin = meta['clock']['origin']
    if meta['kind'] == 'reference':
        if tracked:
            if 'platform' not in meta['producer']:
                add('pack.json', '$.producer.platform', 'required for a reference pack')
            if 'probe_version' in meta['producer']:
                add('pack.json', '$.producer.probe_version', 'a tracked pack has no probe')
            if origin not in TRACKED_ORIGINS:
                add('pack.json', '$.clock.origin', f'a tracked pack must use origin injection or pixel_onset, not {origin!r}')
            if 'frames.json' not in meta['files']:
                add('pack.json', '$.files', 'a tracked pack must list frames.json (the frames it was measured from)')
        else:
            for key in ('platform', 'fixture', 'probe_version'):
                if key not in meta['producer']:
                    add('pack.json', f'$.producer.{key}', 'required for a reference pack')
            if origin in TRACKED_ORIGINS:
                add('pack.json', '$.clock.origin', f'origin {origin!r} requires producer.method "tracked"')
    else:
        for key in ('target', 'flutter', 'font'):
            if key not in meta['producer']:
                add('pack.json', f'$.producer.{key}', 'required for a candidate pack')
        if 'method' in meta['producer']:
            add('pack.json', '$.producer.method', 'only reference packs have a method')
    if directory.name != meta['scenario']:
        add('pack.json', '$.scenario', f'directory is {directory.name!r} but pack says {meta["scenario"]!r}')

    listed = meta['files']
    for name, digest in listed.items():
        file = directory / name
        if not file.is_file():
            if name.startswith('frames/'):
                continue
            add(name, '$', 'listed in pack.json but missing')
        elif sha256_file(file) != digest:
            add(name, '$', 'sha256 does not match pack.json')
    for file in sorted(directory.rglob('*')):
        rel = file.relative_to(directory).as_posix()
        if file.is_file() and rel != 'pack.json' and rel not in listed:
            add(rel, '$', 'file present but not listed in pack.json')
    if problems:
        return problems, notes

    tree = read_json(directory / 'tree.json')
    for p, m in schema.check(tree, 'tree'):
        add('tree.json', p, m)
    ids = [n.get('id') for n in tree.get('nodes', []) if isinstance(n, dict)]
    for dup in sorted({i for i in ids if ids.count(i) > 1}):
        add('tree.json', '$.nodes', f'duplicate node id {dup!r}')
    known = set(ids)

    last_t = -math.inf
    for line_no, line in enumerate((directory / 'motion.jsonl').read_text(encoding='utf-8').splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError as exc:
            add('motion.jsonl', '$', f'invalid JSON: {exc}', line_no)
            continue
        row_problems = schema.check(row, 'motion-row')
        for p, m in row_problems:
            add('motion.jsonl', p, m, line_no)
        if row_problems:
            continue
        if row['node'] not in known:
            add('motion.jsonl', '$.node', f'unknown node {row["node"]!r} (not in tree.json)', line_no)
        if row['t_ms'] < last_t:
            add('motion.jsonl', '$.t_ms', f'rows must be sorted by t_ms ({row["t_ms"]} after {last_t})', line_no)
        last_t = row['t_ms']
        if meta['kind'] == 'reference' and row['source'] == 'sampled':
            add('motion.jsonl', '$.source', 'reference packs cannot contain Flutter-sampled rows', line_no)
        if meta['kind'] == 'candidate' and row['source'] != 'sampled':
            add('motion.jsonl', '$.source', 'candidate rows must be source "sampled"', line_no)
        if meta['kind'] == 'reference' and tracked and row['source'] in ('measured', 'seeked'):
            add('motion.jsonl', '$.source', f'a tracked pack has no probe, so no {row["source"]!r} rows', line_no)
        if row['source'] == 'tracked':
            if not tracked:
                add('motion.jsonl', '$.source', 'tracked rows need producer.method "tracked"', line_no)
            for key in UNCERTAINTY_FIELDS:
                if key not in row:
                    add('motion.jsonl', f'$.{key}', 'required for a tracked row', line_no)
            if row['property'] == 'color':
                add('motion.jsonl', '$.property', 'tracked rows cannot be color (no scalar uncertainty)', line_no)
        else:
            for key in UNCERTAINTY_FIELDS:
                if key in row:
                    add('motion.jsonl', f'$.{key}', 'only tracked rows carry uncertainty', line_no)
        if row['property'] == 'color' and not (isinstance(row['value'], str) and len(row['value']) == 9):
            add('motion.jsonl', '$.value', 'color values must be #AARRGGBB', line_no)
        if row['property'] != 'color' and not isinstance(row['value'], (int, float)):
            add('motion.jsonl', '$.value', 'non-color values must be numbers', line_no)

    inputs = []
    for line_no, line in enumerate((directory / 'inputs.jsonl').read_text(encoding='utf-8').splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError as exc:
            add('inputs.jsonl', '$', f'invalid JSON: {exc}', line_no)
            continue
        for p, m in schema.check(row, 'input-row'):
            add('inputs.jsonl', p, m, line_no)
        inputs.append((line_no, row))
    times = [r.get('t_ms') for _, r in inputs]
    if any(isinstance(a, (int, float)) and isinstance(b, (int, float)) and b < a for a, b in zip(times, times[1:])):
        add('inputs.jsonl', '$.t_ms', 'rows must be sorted by t_ms')
    if origin in ('first_touch_down', 'injection'):
        downs = [(n, r) for n, r in inputs if r.get('event') == 'down']
        if not downs:
            add('inputs.jsonl', '$', f'clock origin is {origin} but there is no down event')
        elif downs[0][1].get('t_ms') != 0:
            add('inputs.jsonl', '$.t_ms', 'the first down event must be at t_ms 0 (clock origin)', downs[0][0])

    if (directory / 'frames.json').is_file():
        frames = read_json(directory / 'frames.json')
        for p, m in schema.check(frames, 'frames'):
            add('frames.json', p, m)
        missing = 0
        for frame in frames.get('frames', []) if isinstance(frames, dict) else []:
            if not isinstance(frame, dict) or 'file' not in frame:
                continue
            if listed.get(frame['file']) != frame.get('sha256'):
                add('frames.json', '$.frames', f'{frame["file"]} hash differs from pack.json files')
            if not (directory / frame['file']).is_file():
                missing += 1
        if missing:
            notes.append({'code': 'frames_unavailable',
                          'message': f'{missing} frame(s) listed but not on disk; structured checks still run'})
    return problems, notes


def validate_map(mapping: dict) -> list[Problem]:
    return [Problem('map.json', p, m) for p, m in schema.check(mapping, 'map')]


def validate_spec(spec: dict) -> list[Problem]:
    return [Problem('spec.json', p, m) for p, m in schema.check(spec, 'spec')]
