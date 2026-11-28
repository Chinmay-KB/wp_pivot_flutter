"""Turn raw Flutter probe output (render_test.dart) into a candidate pack."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

from . import __version__, pack
from .errors import ToolError


INTEGER_KEYS = {'schema_version', 'font_weight', 'pointer'}


def as_floats(value, key=None):
    """Every number becomes a float except schema versions, font weights and pointer ids."""
    if isinstance(value, dict):
        return {k: as_floats(v, k) for k, v in value.items()}
    if isinstance(value, list):
        return [as_floats(v, key) for v in value]
    if isinstance(value, int) and not isinstance(value, bool) and key not in INTEGER_KEYS:
        return float(value)
    return value


def finalize(raw: Path, reference: Path, out: Path, *, target: str, flutter_version: str,
             renderer: str | None = None, chrome: str | None = None) -> dict:
    """Write a candidate pack into `out` from the raw files in `raw`.

    The candidate shares the reference's component, scenario, viewport, theme,
    accent and clock; only the producer, tree, motion and frames differ.
    """
    raw, reference, out = Path(raw), Path(reference), Path(out)
    required = ('tree.json', 'motion.jsonl', 'inputs.jsonl', 'render.json')
    missing = [name for name in required if not (raw / name).is_file()]
    if missing:
        raise ToolError('render_failed', f'Flutter probe output is missing {missing}', path=str(raw))
    ref_meta = pack.read_json(reference / 'pack.json')
    # The web target's JSON cannot tell 69 from 69.0; normalise numbers so
    # both targets write byte-identical packs for identical values.
    render = pack.read_json(raw / 'render.json')
    tree = as_floats(pack.read_json(raw / 'tree.json'))
    motion = [as_floats(r) for r in pack.read_jsonl(raw / 'motion.jsonl')]
    inputs = pack.read_jsonl(raw / 'inputs.jsonl')
    frames = None
    if render.get('frames'):
        entries = []
        for frame in render['frames']:
            data = (raw / frame['file']).read_bytes()
            target_file = out / frame['file']
            target_file.parent.mkdir(parents=True, exist_ok=True)
            target_file.write_bytes(data)
            entries.append({'file': frame['file'], 't_ms': frame['t_ms'], 'sha256': hashlib.sha256(data).hexdigest(),
                            'width': int.from_bytes(data[16:20], 'big'), 'height': int.from_bytes(data[20:24], 'big'),
                            'kind': frame['kind']})
        frames = {'schema_version': 1, 'bundle': None, 'frames': entries}
    meta = {key: ref_meta[key] for key in ('schema_version', 'component', 'scenario', 'viewport', 'theme', 'accent', 'clock')}
    meta['kind'] = 'candidate'
    meta['producer'] = {'tool': 'wpfidelity', 'tool_version': __version__, 'target': target, 'flutter': flutter_version,
                        'renderer': renderer, 'chrome': chrome, 'font': render['font']}
    meta['truncated'] = False
    meta['spec_sha256'] = ref_meta.get('spec_sha256')
    return pack.write(out, meta, tree, motion, inputs, frames, extra_files={'render.json': json.dumps(render, indent=2) + '\n'})
