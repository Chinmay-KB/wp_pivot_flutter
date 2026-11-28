"""Fidelity score (#89): definition properties."""
import random
import unittest

from wpfidelity import scoring
from wpfidelity.diff import Check

CONFIG = scoring.load()


def check(category='geometry', unit='px', error=0.0, tolerance=0.0, passed=None, kind='value'):
    if passed is None:
        passed = error is None or error <= tolerance + 1e-6
    return Check(category, unit, error, tolerance, passed, True, kind)


def mixed(n=60, seed=1):
    rng = random.Random(seed)
    cats = [('geometry', 'px'), ('motion', 'px'), ('motion', 'ms'), ('colour', 'levels'), ('text', 'px'),
            ('pixels', 'pixel_fraction'), ('structure', 'none')]
    out = []
    for _ in range(n):
        cat, unit = rng.choice(cats)
        if unit == 'none':
            out.append(check(cat, unit, None, None, passed=rng.random() > 0.2))
        else:
            out.append(check(cat, unit, rng.uniform(0, 20), rng.choice([0.0, 1.0])))
    return out


class ScoreTests(unittest.TestCase):
    def test_identical_scores_100(self):
        checks = [check(c, u) for c, u in (('geometry', 'px'), ('motion', 'ms'), ('colour', 'levels'), ('text', 'px'),
                                           ('pixels', 'pixel_fraction'), ('structure', 'none'))]
        self.assertEqual(scoring.score_checks(checks, True, CONFIG)['score'], 100.0)

    def test_any_failure_caps_at_99_9(self):
        checks = [check() for _ in range(10_000)] + [check(error=0.001, tolerance=0.0)]
        self.assertLessEqual(scoring.score_checks(checks, True, CONFIG)['score'], 99.9)

    def test_score_never_increases_when_an_error_grows(self):
        base = mixed()
        previous = None
        for error in [0, 0.5, 1, 2, 4, 8, 16, 100]:
            checks = base + [check('geometry', 'px', error, 0.0)]
            s = scoring.score_checks(checks, True, CONFIG)['raw']
            if previous is not None:
                self.assertLessEqual(s, previous + 1e-12, error)
            previous = s

    def test_linear_falloff_to_zero_at_tolerance_plus_span(self):
        spans = CONFIG['spans']
        self.assertEqual(scoring.check_value(check(error=1.0, tolerance=1.0), spans), 1.0)
        self.assertAlmostEqual(scoring.check_value(check(error=5.0, tolerance=1.0), spans), 0.5)
        self.assertEqual(scoring.check_value(check(error=9.0, tolerance=1.0), spans), 0.0)
        self.assertEqual(scoring.check_value(check(error=50.0, tolerance=1.0), spans), 0.0)

    def test_invariant_to_check_order(self):
        checks = mixed(200, seed=7)
        expected = scoring.score_checks(checks, True, CONFIG)
        for seed in range(5):
            shuffled = checks[:]
            random.Random(seed).shuffle(shuffled)
            self.assertEqual(scoring.score_checks(shuffled, True, CONFIG), expected)

    def test_missing_node_scores_zero(self):
        self.assertEqual(scoring.check_value(check('structure', 'none', None, None, passed=False), CONFIG['spans']), 0.0)

    def test_waived_findings_still_lose_points(self):
        # A waiver changes pass/fail, not the check's error: the check still scores below 1.
        waived = check(error=3.0, tolerance=1.0, passed=False)
        out = scoring.score_checks([check(), waived], True, CONFIG)
        self.assertLess(out['raw'], 100.0)
        self.assertFalse(out['all_within_tolerance'])

    def test_typography_unverified_without_segoe(self):
        checks = [check(), check('text', 'px', error=50.0, tolerance=1.0)]
        out = scoring.score_checks(checks, False, CONFIG)
        self.assertEqual(out['categories']['typography']['status'], 'unverified')
        self.assertEqual(out['score'], 100.0)
        self.assertFalse(out['verified_typography'])

    def test_reference_checks_are_not_scored(self):
        out = scoring.score_checks([check(), check(error=99.0, kind='reference_disagrees')], True, CONFIG)
        self.assertEqual(out['score'], 100.0)

    def test_package_counts_missing_components_as_zero(self):
        self.assertEqual(scoring.package_score({'a': 100.0, 'b': None}), (50.0, ['b']))

    def test_package_lists_every_shipped_control(self):
        shipped = CONFIG['package']['components']
        self.assertIn('toggle-switch', shipped)
        self.assertGreaterEqual(len(shipped), 8)

    def test_weights_sum_to_100_and_version_is_set(self):
        self.assertEqual(sum(CONFIG['weights'].values()), 100)
        self.assertEqual(CONFIG['score_version'], 1)
        self.assertEqual(set(CONFIG['categories'].values()), set(CONFIG['weights']))


if __name__ == '__main__':
    unittest.main()
