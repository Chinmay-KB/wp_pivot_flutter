"""capture with the emulator mocked (#76). The guest export is the real probe export in tests/data."""
import shutil
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest import mock

from wpfidelity import emulator, pack
from wpfidelity.cli import run
from wpfidelity.commands import capture

DATA = Path(__file__).resolve().parent / 'data' / 'probe_wifi_tap'


def png(shade: int) -> bytes:
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    raw = b''.join(b'\x00' + bytes([shade, shade, shade]) * 4 for _ in range(4))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 4, 4, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))


class FakeGlance:
    """Stands in for emulator.Glance: records calls, serves screenshots, exports the test probe data."""

    def __init__(self, app):
        self.calls = []
        self.shade = 0
        self.opened = False

    def open(self):
        self.opened = True
        return {'ready': True, 'vm': 'fake', 'display_width': 480, 'display_height': 800}

    def close(self):
        self.opened = False

    def call(self, op, **args):
        self.calls.append((op, args))
        if op in ('tap', 'swipe', 'gesture'):
            self.shade = 200
        return {'sent': op}

    def screenshot(self):
        return png(self.shade)

    def deploy(self, xap):
        self.calls.append(('deploy', {'xap': str(xap)}))

    def launch(self, product_id):
        self.calls.append(('launch', {'product_id': product_id}))
        self.shade = 0

    def export_storage(self, product_id, out):
        target = out / 'IsolatedStore'
        shutil.copytree(DATA, target)
        return out


class CaptureTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.xap = self.root / 'Fixture.xap'
        self.xap.write_bytes(b'xap')
        self.fake = None

        def make(app):
            self.fake = FakeGlance(app)
            return self.fake
        self.patches = [
            mock.patch.object(emulator, 'Glance', side_effect=make),
            mock.patch.object(capture, 'build_fixture', return_value=self.xap),
            mock.patch.object(emulator.time, 'sleep'),
        ]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def capture(self, *extra):
        return run(['capture', 'toggle-switch', '--scenario', 'wifi_tap', '--glance-app', str(self.root),
                    '--out', str(self.root / 'packs'), *extra])

    def test_capture_writes_a_valid_pack_with_stills(self):
        obj, code = self.capture('--repeat', '2')
        self.assertEqual(code, 0, obj)
        entry = obj['packs'][0]
        target = Path(entry['path'])
        self.assertEqual(target, self.root / 'packs' / 'toggle-switch' / 'wifi_tap')
        problems, notes = pack.validate(target)
        self.assertEqual(problems, [])
        frames = pack.load(target).frames['frames']
        self.assertEqual([f['kind'] for f in frames], ['rest', 'rest'])
        self.assertLess(frames[0]['t_ms'], 0)
        self.assertEqual(pack.load(target).meta['producer']['xap_sha256'], pack.sha256_file(self.xap))
        self.assertEqual(entry['repeat'], {'runs': 2, 'tree_identical': True, 'motion_max_delta_px': 0.0,
                                           'onset_delta_ms': 0.0, 'input_max_delta_px': 0.0,
                                           'motion_within_tolerance': True})
        ops = [c[0] for c in self.fake.calls]
        self.assertEqual(ops.count('launch'), 2)
        self.assertIn(('tap', {'x': 382, 'y': 167}), self.fake.calls)
        self.assertIn(('key', {'name': 'back'}), self.fake.calls)
        self.assertFalse(self.fake.opened, 'bridge must be closed afterwards')

    def test_existing_pack_needs_replace(self):
        self.assertEqual(self.capture()[1], 0)
        obj, code = self.capture()
        self.assertEqual((code, obj['error']['code']), (2, 'usage'))
        self.assertEqual(self.capture('--replace')[1], 0)

    def test_unknown_scenario(self):
        obj, code = run(['capture', 'toggle-switch', '--scenario', 'nope', '--glance-app', str(self.root)])
        self.assertEqual((code, obj['error']['code']), (2, 'unknown_scenario'))


class EnvironmentTests(unittest.TestCase):
    def test_missing_glance_is_environment_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            obj, code = run(['capture', 'toggle-switch', '--glance-app', tmp, '--out', tmp])
        self.assertEqual((code, obj['error']['code']), (2, 'environment'))

    def test_attached_bridge_is_refused(self):
        glance = emulator.Glance.__new__(emulator.Glance)
        glance.bridge = None
        with mock.patch.object(emulator, 'bridge_processes', return_value=[4242]):
            with self.assertRaises(emulator.ToolError) as ctx:
                emulator.Glance.open(glance)
        self.assertIn('4242', ctx.exception.message)


if __name__ == '__main__':
    unittest.main()
