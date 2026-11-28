import unittest

from wpfidelity import config, tolerances
from wpfidelity.errors import ToolError
from wpfidelity.findings import Finding, rank, summarize


class ToleranceTests(unittest.TestCase):
    def test_checked_in_defaults_match_code_defaults(self):
        cfg = config.load()
        tol = tolerances.parse('', cfg.default_tolerances())
        for key, value in tolerances.DEFAULTS.items():
            self.assertAlmostEqual(tol[key], value, places=12, msg=key)

    def test_tightening_needs_no_reason(self):
        tol = tolerances.parse('[tolerances.motion]\npx = 0.5\n')
        self.assertEqual(tol['motion.px'], 0.5)

    def test_loosening_without_reason_is_refused(self):
        with self.assertRaises(ToolError) as ctx:
            tolerances.parse('[tolerances.motion]\npx = 2.0\n')
        self.assertEqual(ctx.exception.code, 'tolerance_weakened')

    def test_loosening_with_reason_is_accepted_and_reported(self):
        tol = tolerances.parse('[tolerances.motion]\npx = 2.0\n[reasons]\n"motion.px" = "compositor rounding, see #99"\n')
        self.assertEqual(tol['motion.px'], 2.0)
        self.assertIn('motion.px', tol.to_json()['reasons'])

    def test_unknown_key_is_refused(self):
        with self.assertRaises(ToolError):
            tolerances.parse('[tolerances.motion]\nspeed = 1\n')

    def test_waiver_requires_reason(self):
        with self.assertRaises(ToolError):
            tolerances.parse('[[waivers]]\nnode = "wifi.thumb"\nproperty = "x"\n')

    def test_waiver_matching_with_glob_scenario_and_cap(self):
        tol = tolerances.parse('[[waivers]]\nnode = "*.thumb"\nproperty = "x"\nscenario = "wifi_*"\n'
                               'max_delta = 1.5\nreason = "subpixel snap"\n')
        self.assertIsNotNone(tol.waiver_for('wifi_tap', 'wifi.thumb', 'x', 1.0))
        self.assertIsNone(tol.waiver_for('wifi_tap', 'wifi.thumb', 'x', 2.0))
        self.assertIsNone(tol.waiver_for('bluetooth_tap', 'bluetooth.thumb', 'x', 1.0))

    def test_waiver_scoped_to_one_render_target(self):
        tol = tolerances.parse('[[waivers]]\nnode = "*.label"\nproperty = "ink_bounds"\ntarget = "chrome"\n'
                               'max_delta = 2.0\nreason = "engine glyph fitting"\n')
        self.assertIsNotNone(tol.waiver_for('wifi_tap', 'wifi.label', 'ink_bounds', 2.0, 'chrome'))
        self.assertIsNone(tol.waiver_for('wifi_tap', 'wifi.label', 'ink_bounds', 2.0, 'tester'))
        self.assertIsNone(tol.waiver_for('wifi_tap', 'wifi.label', 'ink_bounds', 2.0))   # default target: tester
        self.assertIsNone(tol.waiver_for('wifi_tap', 'wifi.label', 'ink_bounds', 3.0, 'chrome'))
        # Without a target a waiver applies to every target, as before.
        everywhere = tolerances.parse('[[waivers]]\nnode = "*"\nproperty = "x"\nreason = "r"\n')
        self.assertIsNotNone(everywhere.waiver_for('s', 'n', 'x', 1.0, 'chrome'))
        self.assertIsNotNone(everywhere.waiver_for('s', 'n', 'x', 1.0, 'tester'))

    def test_zero_tolerance_absorbs_float_noise_only(self):
        tol = tolerances.parse('')
        self.assertTrue(tol.within('geometry.edge_px', 1e-9))
        self.assertFalse(tol.within('geometry.edge_px', 0.01))


def finding(category, delta, tol=1.0, node='n', waived=False):
    return Finding(component='c', scenario='s', category=category, node=node, property='x', expected=0, actual=delta,
                   delta=delta, unit='px', tolerance=tol, source='test', message='m', waived=waived)


class FindingTests(unittest.TestCase):
    def test_rank_by_waived_category_then_excess(self):
        items = [finding('colour', 5), finding('geometry', 2, node='a'), finding('geometry', 9, node='b'),
                 finding('structure', None), finding('geometry', 50, node='z', waived=True)]
        order = [(f.category, f.node) for f in rank(items)]
        self.assertEqual(order, [('structure', 'n'), ('geometry', 'b'), ('geometry', 'a'), ('colour', 'n'), ('geometry', 'z')])

    def test_summary_caps_and_counts_unwaived(self):
        items = [finding('geometry', i + 2, node=str(i)) for i in range(12)] + [finding('text', 3, waived=True)]
        out = summarize(items, max_findings=10)
        self.assertEqual(len(out['findings']), 10)
        self.assertTrue(out['truncated'])
        self.assertEqual(out['counts']['total'], 12)
        self.assertEqual(out['counts']['waived'], 1)

    def test_id_is_stable_and_readable(self):
        self.assertEqual(finding('geometry', 1).id, 'c/s/n/x')


if __name__ == '__main__':
    unittest.main()
