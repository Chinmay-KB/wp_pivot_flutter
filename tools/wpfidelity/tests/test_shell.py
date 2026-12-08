"""Tracked references and shell components in diff and convert (#129).

Synthetic flip: the plane's projected height falls from 210 to 12 over 200 ms on a
cosine-shaped curve. The reference is sampled every 33.3 ms the way a 30 fps capture
would, with its capture interval as time uncertainty; the candidate is sampled every
millisecond the way the Flutter probe does."""
import math
import tempfile
import unittest
from pathlib import Path

from wpfidelity import components, native, pack, tolerances
from wpfidelity.diff import Differ
from wpfidelity.errors import ToolError

COMPONENT = components.load('live-tile-flip')
NODE = 'tile.plane'
DURATION = 200.0
FINE = 16.7     # 60 fps: timing can be verified
UV = 0.5        # reference uncertainty on a value, px (within the 1 px tolerance)
HEIGHT = (210.0, 12.0)


def curve(t, duration=DURATION, offset=0.0, delay=0.0):
    u = min(max((t - delay) / duration, 0.0), 1.0)
    return HEIGHT[0] + (HEIGHT[1] - HEIGHT[0]) * math.sin(u * math.pi / 2) + offset


def reference(origin='pixel_onset', *, with_input=False, uv=UV, delay=0.0, first=0.0, interval=FINE):
    # `first` is when the capture saw the first changed frame; pixel_onset puts t = 0 there.
    n = int(600 / interval)
    times = [first + interval * i for i in range(n)]
    rows = [{'t_ms': round(t - first, 3), 'node': NODE, 'property': 'height', 'value': round(curve(t, delay=delay), 4),
             'source': 'tracked', 'uncertainty_ms': interval, 'uncertainty': uv} for t in times]
    inputs = []
    if with_input:
        inputs = [{'t_ms': 0.0, 'event': 'down', 'pointer': 0, 'x': 100.0, 'y': 300.0},
                  {'t_ms': 50.0, 'event': 'up', 'pointer': 0, 'x': 100.0, 'y': 300.0}]
    meta = {'kind': 'reference', 'clock': {'origin': origin}, 'producer': {'method': 'tracked'}}
    return pack.Pack(Path('ref'), meta, {'nodes': []}, rows, inputs, None)


def candidate(fn, *, span=(-100, 700)):
    rows = [{'t_ms': float(t), 'node': NODE, 'property': 'height', 'value': fn(t), 'source': 'sampled'}
            for t in range(*span)]
    return pack.Pack(Path('cand'), {'kind': 'candidate', 'clock': {'origin': 'pixel_onset'}, 'producer': {}},
                     {'nodes': []}, rows, [], None)


def run(ref, cand):
    differ = Differ(COMPONENT, COMPONENT.tolerances(), None)
    differ.motion('flip', ref, cand)
    return differ


def failing(d):
    return [f for f in d.result.findings if not f.unverified]


class TrackedMotionTests(unittest.TestCase):
    def test_identical_candidate_is_clean(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0)))
        self.assertEqual(d.result.findings, [])
        self.assertTrue(d.result.checks)
        self.assertTrue(all(c.passed and c.verified for c in d.result.checks))

    def test_candidate_starting_late_is_aligned_not_judged_on_latency(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0 - 300.0)))
        self.assertEqual([f.to_json() for f in d.result.findings], [])

    def test_no_delay_or_tracking_finding_for_pixel_onset(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0 - 300.0, offset=40.0)))
        self.assertTrue(d.result.findings)
        self.assertEqual({f.kind for f in d.result.findings} - {'value', 'duration'}, set())

    def test_uncertainty_does_not_raise_the_pass_threshold(self):
        # 1.5 px off against a 1 px tolerance fails whatever (verified) uncertainty the reference has.
        for uv in (0.0, 0.5, 1.0):
            with self.subTest(uv=uv):
                d = run(reference(first=12.0, uv=uv), candidate(lambda t: curve(t + 12.0, offset=1.5)))
                self.assertEqual([f.kind for f in failing(d)], ['value'])
                f = failing(d)[0]
                self.assertEqual(f.tolerance, 1.0)
                self.assertAlmostEqual(abs(f.delta), 1.5, delta=0.3)   # the raw distance
                self.assertIn('+-', f.source)

    def test_offset_within_the_tolerance_passes(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, offset=0.8)))
        self.assertEqual(d.result.findings, [])
        self.assertEqual(d.tol['motion.px'], 1.0)

    def test_value_uncertainty_above_the_tolerance_is_unverified_and_never_passes(self):
        d = run(reference(first=12.0, uv=3.0), candidate(lambda t: curve(t + 12.0, offset=0.0)))
        self.assertEqual(failing(d), [])
        self.assertTrue(any(f.unverified and 'exceeds' in f.message for f in d.result.findings))
        self.assertEqual([c for c in d.result.checks if c.unit == 'px'], [])   # no passing check recorded
        d = run(reference(first=12.0, uv=3.0), candidate(lambda t: curve(t + 12.0, offset=30.0)))
        self.assertEqual(failing(d), [])   # unverified findings never fail

    def test_wrong_duration_is_a_duration_finding(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, duration=2 * DURATION)))
        self.assertEqual([f.kind for f in failing(d)], ['duration'])
        f = failing(d)[0]
        self.assertGreater(f.actual, f.expected)
        self.assertAlmostEqual(f.tolerance, 16.67, places=1)

    def test_a_slower_candidate_is_not_excused_by_the_capture_interval(self):
        # 30 fps: the duration check is unverified, not passing. +40 ms must not read as a clean pass.
        ref = reference(first=12.0, interval=33.3)
        d = run(ref, candidate(lambda t: curve(t + 12.0, duration=DURATION + 40.0)))
        self.assertEqual([f.kind for f in failing(d)], ['value'])   # the curve is still honestly wrong
        self.assertTrue(any(f.kind == 'duration' and f.unverified for f in d.result.findings))
        self.assertEqual([c for c in d.result.checks if c.unit == 'ms'], [])

    def test_slow_capture_makes_every_timing_check_unverified(self):
        ref = reference('injection', with_input=True, delay=170.0, interval=50.0)
        d = run(ref, candidate(lambda t: curve(t, delay=170.0 + 150.0), span=(-60, 900)))
        self.assertEqual([f for f in failing(d) if f.unit == 'ms'], [])
        self.assertTrue(any(f.unverified and f.unit == 'ms' for f in d.result.findings))

    def test_candidate_that_never_moves(self):
        d = run(reference(first=12.0), candidate(lambda t: HEIGHT[0]))
        self.assertEqual([f.kind for f in failing(d)], ['value'])
        self.assertIn('never does', failing(d)[0].message)

    def test_missing_series(self):
        cand = candidate(lambda t: curve(t))
        cand.motion[:] = []
        d = run(reference(), cand)
        self.assertEqual([f.kind for f in d.result.findings], ['missing_series'])

    def test_huge_uncertainty_is_reported_not_silently_skipped(self):
        d = run(reference(first=12.0, uv=100.0), candidate(lambda t: curve(t + 12.0, offset=50.0)))
        self.assertEqual([f.kind for f in d.result.findings], ['reference_unresolved'])
        self.assertTrue(d.result.findings[0].unverified)
        self.assertEqual(d.result.checks, [])

    def test_rest_noise_is_not_motion(self):
        ref = reference(first=12.0, uv=0.9)
        rest = [{'t_ms': -100.0 + FINE * i, 'node': NODE, 'property': 'height', 'value': 210.0 + n,
                 'source': 'tracked', 'uncertainty_ms': FINE, 'uncertainty': 0.9}
                for i, n in enumerate((0.0, 0.9, -0.8))]
        ref.motion[:0] = rest
        d = run(ref, candidate(lambda t: curve(t + 12.0)))
        self.assertEqual(failing(d), [])


class InjectionTests(unittest.TestCase):
    """An injection origin keeps latency: t = 0 is the host's injection time."""

    def ref(self, interval=FINE):
        return reference('injection', with_input=True, delay=170.0, interval=interval)

    def test_identical_candidate_is_clean(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0), span=(-60, 700)))
        self.assertEqual(d.result.findings, [])

    def test_late_start_is_a_delay_finding(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0 + 150.0), span=(-60, 900)))
        self.assertEqual([f.kind for f in failing(d)], ['delay'])
        self.assertAlmostEqual(failing(d)[0].delta, 150.0, delta=5.0)

    def test_small_extra_latency_beyond_tolerance_fails_at_60_fps(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0 + 40.0), span=(-60, 900)))
        self.assertIn('delay', [f.kind for f in failing(d)])


class MethodGuardTests(unittest.TestCase):
    def test_shell_component_rejects_a_probe_reference(self):
        d = Differ(COMPONENT, COMPONENT.tolerances(), None)
        probe_ref = reference()
        probe_ref.meta['producer'] = {}
        for call in (lambda: d.require_method(probe_ref), lambda: d.motion('s', probe_ref, candidate(curve))):
            with self.assertRaises(ToolError) as ctx:
                call()
            self.assertEqual(ctx.exception.code, 'pack_invalid')

    def test_probe_component_rejects_a_tracked_reference(self):
        d = Differ(components.load('toggle-switch'), components.load('toggle-switch').tolerances(), None)
        with self.assertRaises(ToolError) as ctx:
            d.motion('s', reference(), candidate(curve))
        self.assertEqual(ctx.exception.code, 'pack_invalid')
        with self.assertRaises(ToolError):
            d.static('s', reference(), candidate(curve), True)


class ShellComponentTests(unittest.TestCase):
    def test_component_is_a_shell_component_with_default_tolerances(self):
        self.assertEqual(COMPONENT.kind, 'shell')
        defaults = tolerances.parse('', COMPONENT.cfg.default_tolerances())
        for key in tolerances.DEFAULTS:
            self.assertEqual(COMPONENT.tolerances()[key], defaults[key], key)
        self.assertEqual(COMPONENT.tolerances().to_json()['reasons'], {})

    def test_loosening_without_a_reason_is_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'tolerances.toml'
            path.write_text('schema_version = 1\n[tolerances.motion]\npx = 3.0\n', encoding='utf-8')
            with self.assertRaises(ToolError) as ctx:
                tolerances.load(path, COMPONENT.cfg.default_tolerances())
            self.assertEqual(ctx.exception.code, 'tolerance_weakened')

    def test_probe_convert_refuses_a_shell_component(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ToolError) as ctx:
                native.convert(Path(tmp), COMPONENT, 'x', Path(tmp) / 'out')
            self.assertEqual(ctx.exception.code, 'usage')
            self.assertIn('shell', ctx.exception.message)

    def test_tracked_pack_is_written_and_validates(self):
        ref = reference(first=12.0)
        tree = {'schema_version': 1, 'nodes': [
            {'id': 'tile.root', 'type': 'Tile', 'bounds': [24.0, 24.0, 210.0, 210.0], 'opacity': 1.0},
            {'id': 'tile.plane', 'type': 'Tile', 'bounds': [24.0, 24.0, 210.0, 210.0], 'opacity': 1.0}]}
        frames = {'schema_version': 1, 'bundle': None, 'frames': [
            {'file': 'frames/rest.png', 't_ms': -500.0, 'sha256': '0' * 64, 'width': 480, 'height': 800, 'kind': 'rest'}]}
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'flip_passive'
            meta = native.tracked_pack(COMPONENT, 'flip_passive', out, origin='pixel_onset', platform='wp8.1-emulator-wvga',
                                       tree=tree, motion=ref.motion, frames=frames, accent='#FF1BA1E2')
            self.assertEqual(meta['producer']['method'], 'tracked')
            problems, _ = pack.validate(out)
            self.assertEqual(problems, [], [str(p) for p in problems])
            with self.assertRaises(ToolError) as ctx:
                native.tracked_pack(COMPONENT, 'x', Path(tmp) / 'bad', origin='scene_start', platform='p', tree=tree,
                                    motion=ref.motion, frames=frames)
            self.assertEqual(ctx.exception.code, 'usage')

    def test_invalid_tracked_pack_leaves_nothing_behind(self):
        ref = reference(first=12.0)
        bad = [dict(r) for r in ref.motion]
        bad[0].pop('uncertainty')
        frames = {'schema_version': 1, 'bundle': None, 'frames': []}
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'packs' / 'flip_passive'
            with self.assertRaises(Exception):
                native.tracked_pack(COMPONENT, 'flip_passive', out, origin='pixel_onset', platform='p',
                                    tree={'schema_version': 1, 'nodes': []}, motion=bad, frames=frames)
            self.assertFalse(out.exists())
            self.assertEqual(list(out.parent.iterdir()), [])

    def test_tracked_pack_refuses_a_probe_component(self):
        toggle = components.load('toggle-switch')
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ToolError) as ctx:
                native.tracked_pack(toggle, 'x', Path(tmp) / 'o', origin='injection', platform='p', tree={}, motion=[],
                                    frames={})
            self.assertEqual(ctx.exception.code, 'usage')


if __name__ == '__main__':
    unittest.main()
