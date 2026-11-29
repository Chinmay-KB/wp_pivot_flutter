"""Native probe export -> reference pack converter (#74).

tests/data/probe_wifi_tap/ is a real export: tools/wpfidelity/fixtures/native_toggle_switch with
FidelityProbe.cs, one tap on the Wi-Fi switch, Back, ISETool export.
"""
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from wpfidelity import components, native, pack
from wpfidelity.errors import ToolError

DATA = Path(__file__).resolve().parent / 'data' / 'probe_wifi_tap'


class ConverterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.out = Path(cls.tmp.name) / 'wifi_tap'
        cls.component = components.load('toggle-switch')
        cls.meta = native.convert(DATA, cls.component, 'wifi_tap', cls.out, xap_sha256='a' * 64)
        cls.pack = pack.load(cls.out)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_output_is_a_valid_reference_pack(self):
        problems, notes = pack.validate(self.out)
        self.assertEqual(problems, [], [str(p) for p in problems])
        self.assertEqual(self.meta['kind'], 'reference')
        self.assertEqual(self.meta['accent'], '#FF3E65FF')  # read from the guest, not assumed
        self.assertEqual(self.meta['producer']['probe_version'], 1)
        self.assertFalse(self.meta['truncated'])

    def test_every_mapped_node_is_present(self):
        self.assertEqual(sorted(self.pack.nodes), sorted(self.component.node_ids()))

    def test_rest_bounds_agree_with_documented_native_observations(self):
        nodes = self.pack.nodes
        # research/components/toggle-switch/native-source.md: Wi-Fi off thumb white
        # x=368..387, y=175..212; track right edge x=456 (pixel-inclusive).
        x, y, w, h = nodes['wifi.thumb_center']['bounds']
        self.assertEqual((x, x + w - 1, y, y + h - 1), (368, 387, 175, 212))
        tx, ty, tw, th = nodes['wifi.track']['bounds']
        self.assertEqual(tx + tw - 1, 456)
        self.assertEqual(nodes['wifi.thumb']['bounds'], [364, 175, 28, 38])
        self.assertEqual(nodes['wifi.track']['background'], '#FF3E65FF')
        self.assertEqual(nodes['wifi.thumb']['border'], {'color': '#FF000000', 'widths': [4, 0, 4, 0]})

    def test_text_comes_from_the_inner_textblock(self):
        header = self.pack.nodes['wifi.header']['text']
        self.assertEqual((header['content'], header['font_family'], header['font_size'], header['font_weight']),
                         ('Wi-Fi', 'Segoe WP', 20, 400))
        self.assertEqual(header['foreground'], '#99FFFFFF')
        label = self.pack.nodes['wifi.label']['text']
        self.assertEqual((label['content'], label['font_family']), ('Off', 'Segoe WP Light'))
        self.assertIsNotNone(label['baseline'])

    def test_disabled_instance_has_effective_opacity(self):
        self.assertAlmostEqual(self.pack.nodes['disabled.header']['opacity'], 0.3, places=4)

    def test_clock_origin_is_first_touch_down(self):
        self.assertEqual(self.pack.inputs[0], {'t_ms': 0.0, 'event': 'down', 'pointer': 0, 'x': 382.0, 'y': 167.0})
        self.assertEqual(self.pack.inputs[-1]['event'], 'up')

    def test_thumb_motion_is_measured_monotonic_and_linear_50ms(self):
        rows = [r for r in self.pack.motion if r['node'] == 'wifi.thumb' and r['property'] == 'translate_x']
        self.assertTrue(all(r['source'] == 'measured' for r in rows))
        values = [r['value'] for r in rows]
        self.assertEqual((values[0], values[-1]), (0.0, 69.0))
        self.assertEqual(values, sorted(values))
        moving = [r for r in rows if 0 < r['value'] < 69]
        self.assertGreaterEqual(len(moving), 4)
        start = moving[0]['t_ms'] - moving[0]['value'] / 69 * 50
        for r in moving:
            self.assertAlmostEqual(r['value'], 69 * (r['t_ms'] - start) / 50, delta=1.0)

    def test_motion_rows_cover_every_tick_in_the_window(self):
        times = sorted({r['t_ms'] for r in self.pack.motion})
        self.assertLess(times[0], 0)
        gaps = [b - a for a, b in zip(times, times[1:])]
        self.assertLess(max(gaps), 40)

    def test_unmapped_named_elements_are_listed(self):
        unmapped = {u['native'] for u in self.pack.tree['unmapped']}
        self.assertIn('Wifi/SwitchRoot', unmapped)

    def test_missing_touch_down_is_a_tool_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            copy = Path(tmp) / 'export'
            shutil.copytree(DATA, copy)
            (copy / 'probe_inputs.csv').write_text('t_ms,event,pointer,x,y\n', encoding='utf-8')
            with self.assertRaises(ToolError):
                native.convert(copy, self.component, 'wifi_tap', Path(tmp) / 'wifi_tap')

    def test_fixture_source_hash_is_stable_and_sensitive(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = Path(tmp) / 'fixture'
            (fixture / 'bin').mkdir(parents=True)
            (fixture / 'Page.cs').write_text('a', encoding='utf-8')
            (fixture / 'bin' / 'out.dll').write_text('x', encoding='utf-8')
            first = native.fixture_source_sha256(fixture, [])
            (fixture / 'bin' / 'out.dll').write_text('y', encoding='utf-8')
            self.assertEqual(first, native.fixture_source_sha256(fixture, []))
            (fixture / 'Page.cs').write_text('b', encoding='utf-8')
            self.assertNotEqual(first, native.fixture_source_sha256(fixture, []))

    def test_fixture_source_hash_ignores_line_endings_and_probe_location(self):
        project = ('<Project>\r\n  <Compile Include="{probe}"><Link>FidelityProbe.cs</Link></Compile>\r\n'
                   '  <Compile Include="{page}" />\r\n</Project>\r\n')
        with tempfile.TemporaryDirectory() as tmp:
            probe = Path(tmp) / 'FidelityProbe.cs'
            probe.write_bytes(b'class Probe {}\r\n')
            fixture = Path(tmp) / 'fixture'
            fixture.mkdir()
            csproj = fixture / 'App.csproj'

            def digest(text: str, newline: bytes = b'\r\n') -> str:
                csproj.write_bytes(text.encode().replace(b'\r\n', newline))
                return native.fixture_source_sha256(fixture, [probe])

            first = digest(project.format(probe='..\\wpfidelity\\native\\FidelityProbe.cs', page='Page.cs'))
            # The probe moved, the fixture moved, or a Linux checkout: same source.
            self.assertEqual(first, digest(project.format(probe='..\\..\\native\\FidelityProbe.cs', page='Page.cs')))
            self.assertEqual(first, digest(project.format(probe='..\\wpfidelity\\native\\FidelityProbe.cs', page='Page.cs'),
                                           newline=b'\n'))
            probe.write_bytes(b'class Probe {}\n')
            self.assertEqual(first, digest(project.format(probe='..\\wpfidelity\\native\\FidelityProbe.cs', page='Page.cs')))
            # Anything else in the project, or the probe's content, still counts.
            self.assertNotEqual(first, digest(project.format(probe='..\\wpfidelity\\native\\FidelityProbe.cs', page='Other.cs')))
            probe.write_bytes(b'class Probe { int x; }\r\n')
            self.assertNotEqual(first, digest(project.format(probe='..\\wpfidelity\\native\\FidelityProbe.cs', page='Page.cs')))


class PressBeforeTouchDownTests(unittest.TestCase):
    """Probe v2 (#114): Silverlight delivers press events, and can render, before the touch-down.

    Rewrites the real export as a press-reactive control would produce it: the thumb starts
    moving 2 ms before the touch-down, after the rest snapshot."""

    def convert(self, platform_extra: dict, input_started: float | None = None) -> pack.Pack:
        component = components.load('toggle-switch')
        with tempfile.TemporaryDirectory() as tmp:
            export = Path(tmp) / 'export'
            shutil.copytree(DATA, export)
            platform = json.loads((export / 'probe_platform.json').read_text(encoding='utf-8-sig'))
            platform.update(platform_extra)
            (export / 'probe_platform.json').write_text(json.dumps(platform), encoding='utf-8')
            values = (export / 'probe_values.csv').read_text(encoding='utf-8').splitlines()
            early = '3921.6828,Wifi/SwitchThumb,translate_x,0.25'   # touch-down is at 3923.6828
            (export / 'probe_values.csv').write_text('\n'.join([values[0], early, *values[1:]]) + '\n', encoding='utf-8')
            if input_started is not None:
                with open(export / 'probe_events.csv', 'a', encoding='utf-8') as f:
                    f.write(f'{input_started},input_started,mouse_down\n')
            native.convert(export, component, 'wifi_tap', Path(tmp) / 'out')
            return pack.load(Path(tmp) / 'out')

    @staticmethod
    def thumb(p: pack.Pack) -> list[tuple[float, float]]:
        return [(r['t_ms'], r['value']) for r in p.motion if r['node'] == 'wifi.thumb' and r['property'] == 'translate_x']

    def test_v2_keeps_changes_after_the_rest_snapshot(self):
        rows = self.thumb(self.convert({'probe_version': 2, 'initial_tree_ms': 3915.0}))
        self.assertEqual(rows[0][1], 0.0)
        first_move = next(t for t, v in rows if v)
        self.assertLess(first_move, 0)
        self.assertGreaterEqual(first_move, -2.0)

    def test_v2_drops_changes_the_rest_snapshot_already_shows(self):
        rows = self.thumb(self.convert({'probe_version': 2, 'initial_tree_ms': 3922.0}))
        self.assertGreater(next(t for t, v in rows if v), 0)

    def test_input_started_is_t0_and_touch_rows_shift_by_the_delivery_lag(self):
        p = self.convert({'probe_version': 2, 'initial_tree_ms': 3915.0}, input_started=3921.6828)
        self.assertEqual((p.inputs[0]['t_ms'], p.inputs[0]['event']), (0.0, 'down'))
        first_move = next(t for t, v in self.thumb(p) if v)
        self.assertGreaterEqual(first_move, 0.0)   # the press handler's change lands at or after t = 0
        self.assertLess(first_move, 1.0)
        self.assertIn('2.000 ms', p.meta['clock']['note'])

    def test_v1_starts_at_the_touch_down(self):
        rows = self.thumb(self.convert({}))
        self.assertGreater(next(t for t, v in rows if v), 0)


if __name__ == '__main__':
    unittest.main()
