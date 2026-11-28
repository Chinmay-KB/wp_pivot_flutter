"""Raw Flutter probe output -> candidate pack (#77)."""
import json
import struct
import tempfile
import unittest
import zlib
from pathlib import Path

from wpfidelity import candidate, pack
from wpfidelity.errors import ToolError

TOOL = Path(__file__).resolve().parents[1]
REFERENCE = TOOL / 'schema' / 'examples' / 'toggle-switch' / 'tiny_tap'


def tiny_png(width=2, height=3) -> bytes:
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    raw = b''.join(b'\x00' + b'\x00\x00\x00' * width for _ in range(height))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))


def write_raw(directory: Path, with_frame=True):
    directory.mkdir(parents=True)
    tree = {'schema_version': 1, 'nodes': [
        {'id': 'wifi.thumb', 'flutter': 'adapter:toggle.thumb', 'type': 'ToggleTrackPainter.thumb',
         'bounds': [375.0, 170.0, 28.0, 38.0], 'opacity': 1.0, 'transform': {'translate_x': 0.0}, 'visible': True},
        {'id': 'wifi.header', 'flutter': 'key:wp-toggle-header', 'type': 'Text', 'bounds': [12.0, 144.0, 45.86, 22.0],
         'opacity': 1.0, 'visible': True,
         'text': {'content': 'Wi-Fi', 'font_family': 'Segoe WP', 'font_size': 20.0, 'font_weight': 300,
                  'foreground': '#FFA6A6A6', 'baseline': 163.28, 'line_bounds': [12.0, 144.0, 45.86, 22.0]}},
        {'id': 'wifi.track', 'type': 'x', 'bounds': [379, 172, 89, 34], 'opacity': 1.0},
    ]}
    (directory / 'tree.json').write_text(json.dumps(tree), encoding='utf-8')
    rows = [{'t_ms': t, 'node': 'wifi.thumb', 'property': 'translate_x', 'value': v, 'source': 'sampled'}
            for t, v in [(65.4, 0.0), (82.3, 63.526)]]
    (directory / 'motion.jsonl').write_text(''.join(json.dumps(r) + '\n' for r in rows), encoding='utf-8')
    (directory / 'inputs.jsonl').write_text((REFERENCE / 'inputs.jsonl').read_text(encoding='utf-8'), encoding='utf-8')
    frames = []
    if with_frame:
        (directory / 'frames').mkdir()
        (directory / 'frames' / 'rest.png').write_bytes(tiny_png())
        frames = [{'file': 'frames/rest.png', 't_ms': -1.0, 'kind': 'rest'}]
    (directory / 'render.json').write_text(json.dumps({'font': 'segoe-wp', 'accent': None, 'frames': frames}), encoding='utf-8')


class FinalizeTests(unittest.TestCase):
    def test_candidate_pack_is_valid_and_inherits_reference_identity(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw, out = Path(tmp) / 'raw', Path(tmp) / 'cand' / 'tiny_tap'
            write_raw(raw)
            meta = candidate.finalize(raw, REFERENCE, out, target='tester', flutter_version='3.47.1')
            problems, notes = pack.validate(out)
            self.assertEqual(problems, [], [str(p) for p in problems])
            self.assertEqual(notes, [])
            ref = pack.read_json(REFERENCE / 'pack.json')
            for key in ('component', 'scenario', 'viewport', 'theme', 'accent', 'clock'):
                self.assertEqual(meta[key], ref[key])
            self.assertEqual(meta['kind'], 'candidate')
            self.assertEqual(meta['producer']['font'], 'segoe-wp')
            frame = pack.load(out).frames['frames'][0]
            self.assertEqual((frame['width'], frame['height']), (2, 3))

    def test_missing_raw_file_is_render_failed(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / 'raw'
            write_raw(raw, with_frame=False)
            (raw / 'motion.jsonl').unlink()
            with self.assertRaises(ToolError) as ctx:
                candidate.finalize(raw, REFERENCE, Path(tmp) / 'cand' / 'tiny_tap', target='tester', flutter_version='x')
            self.assertEqual(ctx.exception.code, 'render_failed')


if __name__ == '__main__':
    unittest.main()
