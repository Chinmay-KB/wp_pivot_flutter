"""Pixel diff, frame bundles and explain helpers (#80)."""
import hashlib
import io
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

from wpfidelity import frames, pack, pixels
from wpfidelity.commands import explain
from wpfidelity.errors import ToolError

try:
    from PIL import Image, ImageDraw
except ImportError:  # pragma: no cover
    Image = None


def make_pack(path: Path, kind='reference', nodes=None, frame_list=None) -> pack.Pack:
    tree = {'schema_version': 1, 'nodes': nodes or []}
    return pack.Pack(path=path, meta={'kind': kind, 'files': {}, 'theme': 'dark'}, tree=tree, motion=[], inputs=[],
                     frames={'schema_version': 1, 'bundle': None, 'frames': frame_list or []})


NODES = [
    {'id': 'a.root', 'type': 'x', 'bounds': [10, 10, 100, 60], 'opacity': 1.0},
    {'id': 'a.thumb', 'type': 'x', 'bounds': [60, 20, 20, 30], 'opacity': 1.0},
    {'id': 'a.header', 'type': 'x', 'bounds': [12, 12, 30, 12], 'opacity': 1.0,
     'text': {'content': 'H', 'font_family': 'Segoe WP', 'font_size': 10, 'font_weight': 400,
              'foreground': '#FFFFFFFF', 'baseline': 22, 'line_bounds': [12, 12, 30, 12]}},
]


@unittest.skipIf(Image is None, 'Pillow not installed')
class PixelTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def image(self, name, draw=None):
        img = Image.new('RGB', (200, 100), (0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rectangle([60, 20, 79, 49], fill=(255, 255, 255))   # thumb
        d.rectangle([14, 14, 30, 20], fill=(200, 200, 200))   # header ink
        if draw:
            draw(d)
        path = self.dir / name
        img.save(path)
        return path

    def compare(self, a, b):
        ref, cand = make_pack(self.dir, nodes=NODES), make_pack(self.dir, 'candidate', nodes=NODES)
        return pixels.compare_still('s', -1.0, a, b, ref, cand, 'root', ['a'], '#FF000000')

    def test_identical_images_have_no_regions(self):
        r = self.compare(self.image('a.png'), self.image('b.png'))
        self.assertEqual((r.differing, r.regions), (0, []))
        self.assertGreater(r.compared, 5000)
        self.assertEqual(r.ink, [('a.header', (14, 14, 31, 21), (14, 14, 31, 21))])

    def test_shifted_part_is_one_region_near_its_node(self):
        r = self.compare(self.image('a.png'), self.image('b.png', lambda d: d.rectangle([80, 20, 81, 49], fill=(255, 255, 255))))
        self.assertEqual(len(r.regions), 1)
        reg = r.regions[0]
        self.assertEqual((reg.bbox, reg.pixels, reg.node), ((80, 20, 82, 50), 60, 'a.thumb'))
        self.assertEqual((reg.expected, reg.actual), ('#FF000000', '#FFFFFFFF'))

    def test_text_is_masked_but_ink_box_is_compared(self):
        r = self.compare(self.image('a.png'), self.image('b.png', lambda d: d.rectangle([14, 14, 35, 20], fill=(200, 200, 200))))
        self.assertEqual(r.differing, 0, 'text pixels never count as region differences')
        self.assertEqual(r.ink[0][2], (14, 14, 36, 21))

    def test_outside_instances_is_ignored(self):
        r = self.compare(self.image('a.png'), self.image('b.png', lambda d: d.rectangle([150, 80, 160, 90], fill=(255, 0, 0))))
        self.assertEqual(r.differing, 0)

    def test_contact_sheet(self):
        r = self.compare(self.image('a.png'), self.image('b.png', lambda d: d.rectangle([80, 20, 81, 49], fill=(255, 255, 255))))
        out = pixels.contact_sheet([r], self.dir / 'sheet.png')
        with Image.open(out) as sheet:
            self.assertEqual(sheet.size, (200 * 3 + 8, 100 + 22))

    def test_still_matching_by_time(self):
        ref = make_pack(self.dir, frame_list=[{'file': 'frames/rest.png', 't_ms': -1.0}, {'file': 'frames/after.png', 't_ms': 1200.0}])
        cand = make_pack(self.dir, 'candidate', frame_list=[{'file': 'frames/rest.png', 't_ms': -1.0},
                                                            {'file': 'frames/t1200_0.png', 't_ms': 1200.0}])
        self.assertEqual([m[0] for m in pixels.match_stills(ref, cand)], [-1.0, 1200.0])


class FrameBundleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.pack_dir = root / 'packs' / 'comp' / 'scen'
        self.pack_dir.mkdir(parents=True)
        self.data = b'\x89PNG fake'
        digest = hashlib.sha256(self.data).hexdigest()
        self.p = pack.Pack(path=self.pack_dir, meta={'files': {'frames/rest.png': digest}}, tree={'nodes': []}, motion=[],
                           inputs=[], frames={'schema_version': 1, 'bundle': 'tag-1/comp-frames.zip',
                                              'frames': [{'file': 'frames/rest.png', 't_ms': -1.0, 'sha256': digest}]})
        self.cache = root / 'cache'
        self.patch = mock.patch.object(frames, 'CACHE', self.cache)
        self.patch.start()

    def tearDown(self):
        self.patch.stop()
        self.tmp.cleanup()

    def bundle(self, payload):
        archive = self.cache / 'tag-1' / 'comp-frames.zip'
        archive.parent.mkdir(parents=True)
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, 'w') as z:
            z.writestr('scen/frames/rest.png', payload)
        archive.write_bytes(buf.getvalue())

    def test_extracts_and_verifies_from_cached_bundle(self):
        self.bundle(self.data)
        self.assertEqual(frames.ensure(self.p), (True, None))
        self.assertEqual((self.pack_dir / 'frames' / 'rest.png').read_bytes(), self.data)

    def test_tampered_bundle_is_a_tool_error(self):
        self.bundle(b'tampered')
        with self.assertRaises(ToolError):
            frames.ensure(self.p)

    def test_unavailable_without_download_is_a_reason_not_an_error(self):
        available, reason = frames.ensure(self.p, download=False)
        self.assertFalse(available)
        self.assertIn('download disabled', reason)


class ExplainTests(unittest.TestCase):
    def test_parse_id(self):
        self.assertEqual(explain.parse_id('toggle-switch/wifi_tap/wifi.thumb/translate_x#duration'),
                         ('toggle-switch', 'wifi_tap', 'wifi.thumb', 'translate_x', 'duration'))
        self.assertEqual(explain.parse_id('c/s/n.p/x')[4], 'value')
        with self.assertRaises(ToolError):
            explain.parse_id('nonsense')

    def test_dart_location_for_a_keyed_part_reaches_the_style(self):
        from wpfidelity import components
        loc = explain.dart_location(components.load('toggle-switch'), 'header')
        self.assertEqual(loc['key']['file'], 'lib/src/wp_toggle_switch.dart')
        self.assertIn('headerKey', loc['used_at']['text'])
        self.assertIn('final headerStyle =', loc['style']['text'])

    def test_dart_location_for_an_adapter_part(self):
        from wpfidelity import components
        loc = explain.dart_location(components.load('toggle-switch'), 'thumb')
        self.assertIn("'toggle.thumb'", loc['adapter']['text'])
        self.assertTrue(any('trackRightInset' in line for line in loc['geometry']['context']))


if __name__ == '__main__':
    unittest.main()
