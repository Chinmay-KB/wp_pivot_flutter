import unittest

from wpfidelity import motion


def ramp(start, duration=50.0, amplitude=69.0, step=16.7, phase=0.0, until=200.0):
    out, t = [], phase
    while t <= until:
        p = min(max((t - start) / duration, 0.0), 1.0)
        out.append((t, amplitude * p))
        t += step
    return out


class MotionTests(unittest.TestCase):
    def test_value_at_interpolates_and_clamps(self):
        s = [(0.0, 0.0), (10.0, 10.0)]
        self.assertEqual(motion.value_at(s, 5.0), 5.0)
        self.assertEqual(motion.value_at(s, -1.0), 0.0)
        self.assertEqual(motion.value_at(s, 99.0), 10.0)

    def test_onset_extrapolates_to_ramp_start(self):
        self.assertAlmostEqual(motion.onset(ramp(start=80.0, phase=3.0)), 80.0, places=6)
        self.assertIsNone(motion.onset([(0, 1.0), (10, 1.0)]))

    def test_same_curve_different_phase_and_onset_agrees(self):
        a = ramp(start=80.0, phase=0.0)
        b = ramp(start=95.0, phase=7.3)
        c = motion.compare(a, b)
        self.assertAlmostEqual(c.delay, 15.0, places=6)
        self.assertEqual(c.max_abs, 0.0)
        self.assertAlmostEqual(c.duration_ref, c.duration_cand, delta=17)

    def test_dense_candidate_with_wrong_easing_is_caught(self):
        reference = ramp(start=80.0)
        # Exponential-out-ish candidate sampled every millisecond.
        import math
        cand = [(t, 69.0 * min(1.0, (1 - math.exp(-6 * max(0.0, t - 80.0) / 50.0)) / (1 - math.exp(-6))))
                for t in [x * 1.0 for x in range(0, 201)]]
        c = motion.compare(reference, cand)
        self.assertGreater(c.max_abs, 10.0)
        self.assertGreater(c.worst_t, 80.0)

    def test_duration_difference_is_measured(self):
        c = motion.compare(ramp(start=50.0, duration=50.0, step=1.0), ramp(start=50.0, duration=80.0, step=1.0))
        self.assertAlmostEqual(c.duration_cand - c.duration_ref, 30.0, delta=2.0)


if __name__ == '__main__':
    unittest.main()
