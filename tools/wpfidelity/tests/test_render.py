"""render (#78): candidate packs from reference packs.

The fast tests fake the Flutter step. The end-to-end test runs the real probe
through `flutter test`; it runs when WPFIDELITY_SLOW=1 (CI sets it) and
Flutter is on PATH.
"""
import os
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from wpfidelity import components, flutter, pack
from wpfidelity.cli import run
from wpfidelity.commands import render as render_cmd

from .test_candidate import write_raw

SLOW = os.environ.get('WPFIDELITY_SLOW') == '1' and shutil.which('flutter')


def fake_probe(component, scenarios, raw_root, **kwargs):
    for scenario, _ in scenarios:
        write_raw(raw_root / scenario, with_frame=False)
    return {s: raw_root / s for s, _ in scenarios}


class RenderTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.patches = [mock.patch.object(flutter, 'run_probe', side_effect=fake_probe),
                        mock.patch.object(flutter, 'executable', return_value='flutter'),
                        mock.patch.object(flutter, 'version', return_value='9.9.9')]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def test_render_writes_valid_candidates_for_every_reference(self):
        out = Path(self.tmp.name) / 'out'
        obj, code = run(['render', 'toggle-switch', '--out', str(out)])
        self.assertEqual(code, 0, obj)
        refs = [p.name for p in components.load('toggle-switch').scenario_dirs()]
        self.assertEqual(obj['scenarios'], refs)
        self.assertEqual(obj['font'], 'segoe-wp')
        self.assertIn('elapsed_ms', obj)
        for scenario in refs:
            problems, _ = pack.validate(out / 'toggle-switch' / scenario)
            self.assertEqual(problems, [], scenario)
            self.assertEqual(pack.load(out / 'toggle-switch' / scenario).meta['producer']['flutter'], '9.9.9')

    def test_never_overwrites(self):
        out = Path(self.tmp.name) / 'exists'
        out.mkdir()
        obj, code = run(['render', 'toggle-switch', '--out', str(out)])
        self.assertEqual((code, obj['error']['code']), (2, 'usage'))

    def test_scenario_filter_and_unknown(self):
        obj, code = run(['render', 'toggle-switch', '--scenario', 'wifi_tap', '--out', str(Path(self.tmp.name) / 'a')])
        self.assertEqual((code, obj['scenarios']), (0, ['wifi_tap']))
        obj, code = run(['render', 'toggle-switch', '--scenario', 'nope'])
        self.assertEqual((code, obj['error']['code']), (2, 'unknown_scenario'))

    def test_chrome_target_uses_the_web_probe(self):
        from wpfidelity import web
        out = Path(self.tmp.name) / 'chrome'
        with mock.patch.object(web, 'run_probe', side_effect=fake_probe) as probe:
            obj, code = run(['render', 'toggle-switch', '--target', 'chrome', '--scenario', 'wifi_tap', '--out', str(out)])
        self.assertEqual(code, 0, obj)
        self.assertTrue(probe.called)
        meta = pack.load(out / 'toggle-switch' / 'wifi_tap').meta['producer']
        self.assertEqual((meta['target'], meta['renderer'], meta['chrome']), ('chrome', 'canvaskit', web.chrome.VERSION))

    def test_all_targets(self):
        from wpfidelity import web
        out = Path(self.tmp.name) / 'all'
        with mock.patch.object(web, 'run_probe', side_effect=fake_probe):
            obj, code = run(['render', 'toggle-switch', '--target', 'all', '--scenario', 'wifi_tap', '--out', str(out)])
        self.assertEqual(code, 0, obj)
        self.assertEqual(set(obj['targets']), {'tester', 'chrome'})

    def test_flutter_failure_surfaces_stderr_tail(self):
        from wpfidelity.errors import ToolError
        with mock.patch.object(flutter, 'run_probe', side_effect=ToolError('render_failed', 'boom', stderr_tail=['x'])):
            obj, code = run(['render', 'toggle-switch'])
        self.assertEqual((code, obj['error']['code'], obj['error']['details']['stderr_tail']), (2, 'render_failed', ['x']))


@unittest.skipUnless(SLOW, 'set WPFIDELITY_SLOW=1 with Flutter on PATH')
class RealRenderTests(unittest.TestCase):
    def test_real_probe_renders_wifi_tap(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'out'
            obj, code = run(['render', 'toggle-switch', '--scenario', 'wifi_tap', '--out', str(out)])
            self.assertEqual(code, 0, obj)
            cand = pack.load(out / 'toggle-switch' / 'wifi_tap')
            self.assertEqual(pack.validate(cand.path)[0], [])
            thumb = [r for r in cand.motion if r['node'] == 'wifi.thumb']
            self.assertEqual((thumb[0]['value'], thumb[-1]['value']), (0.0, 69.0))
            self.assertGreater(len(thumb), 100, 'dense sampling inside the motion window')


if __name__ == '__main__':
    unittest.main()
