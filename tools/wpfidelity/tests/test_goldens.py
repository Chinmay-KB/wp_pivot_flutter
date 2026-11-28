"""Regression goldens (#88): the parts that need no rendering."""
import unittest
from unittest import mock

from wpfidelity import components, goldens, pack
from wpfidelity.cli import run

COMPONENT = components.load('toggle-switch')


class GoldenTests(unittest.TestCase):
    def test_strip_times_cover_rest_motion_and_after(self):
        ref = pack.load(COMPONENT.packs_dir / 'wifi_tap')
        times = goldens.strip_times(ref)
        self.assertEqual(times[0], -1.0)
        self.assertGreater(times[-1], max(r['t_ms'] for r in ref.motion))
        moving = times[1:-1]
        self.assertGreaterEqual(len(moving), 4)
        thumb = {round(r['t_ms'], 3): r['value'] for r in ref.motion if r['node'] == 'wifi.thumb'}
        self.assertTrue(any(0 < thumb.get(t, 0) < 69 for t in moving), 'mid-transition samples are in the strip')

    def test_update_needs_a_reason(self):
        obj, code = run(['golden', 'update', 'toggle-switch'])
        self.assertEqual((code, obj['error']['code']), (2, 'usage'))

    def test_update_refuses_uncommitted_changes_outside_goldens(self):
        with mock.patch.object(goldens, '_git', return_value=' M lib/src/wp_toggle_switch.dart\n?? scratch.txt\n'):
            with self.assertRaises(goldens.ToolError) as ctx:
                goldens._refuse_dirty(COMPONENT)
        self.assertIn('lib/src/wp_toggle_switch.dart', ctx.exception.details['dirty'])
        with mock.patch.object(goldens, '_git', return_value=' M tools/wpfidelity/goldens/x/strip.png\n?? new.txt\n'):
            goldens._refuse_dirty(COMPONENT)  # golden-directory changes and untracked files are fine

    def test_contained_parts_move_with_their_owner(self):
        ref = pack.load(COMPONENT.packs_dir / 'wifi_tap')
        t = max(r['t_ms'] for r in ref.motion)
        self.assertEqual(goldens._translate_at(ref, 'wifi.thumb_center', t), goldens._translate_at(ref, 'wifi.thumb', t))
        self.assertEqual(goldens._translate_at(ref, 'wifi.header', t), 0.0)
        self.assertEqual(goldens._translate_at(ref, 'wifi.thumb', -1.0), 0.0)

    def test_baselines_are_dropped_only_from_text(self):
        tree = {'nodes': [{'id': 'a', 'text': {'content': 'x', 'baseline': 3.0}}, {'id': 'b', 'bounds': [0, 0, 1, 1]}]}
        out = goldens._without_baselines(tree)
        self.assertEqual(out['nodes'][0]['text'], {'content': 'x'})
        self.assertEqual(out['nodes'][1], tree['nodes'][1])

    def test_committed_goldens_exist_for_both_targets(self):
        root = goldens.golden_root(COMPONENT)
        for target in ('tester', 'chrome'):
            for scenario in (p.name for p in COMPONENT.scenario_dirs()):
                strip = root / target / scenario / 'strip.json'
                self.assertTrue(strip.is_file(), strip)
                meta = pack.read_json(strip)
                self.assertEqual(meta['keys']['font'], 'selawik-fallback', 'goldens are Selawik only')


if __name__ == '__main__':
    unittest.main()
