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
INTERVAL = 33.3
UV = 1.0   # reference uncertainty on a value, px
HEIGHT = (210.0, 12.0)


def curve(t, duration=DURATION, offset=0.0, delay=0.0):
    u = min(max((t - delay) / duration, 0.0), 1.0)
    return HEIGHT[0] + (HEIGHT[1] - HEIGHT[0]) * math.sin(u * math.pi / 2) + offset


def reference(origin='pixel_onset', *, with_input=False, uv=UV, delay=0.0, first=0.0):
    # `first` is when the capture saw the first changed frame; pixel_onset puts t = 0 there.
    times = [first + INTERVAL * i for i in range(10)]
    rows = [{'t_ms': round(t - first, 3), 'node': NODE, 'property': 'height', 'value': round(curve(t, delay=delay), 4),
             'source': 'tracked', 'uncertainty_ms': INTERVAL, 'uncertainty': uv} for t in times]
    inputs = []
    if with_input:
        inputs = [{'t_ms': 0.0, 'event': 'down', 'pointer': 0, 'x': 100.0, 'y': 300.0},
                  {'t_ms': 50.0, 'event': 'up', 'pointer': 0, 'x': 100.0, 'y': 300.0}]
    meta = {'kind': 'reference', 'clock': {'origin': origin}, 'producer': {'method': 'tracked'}}
    return pack.Pack(Path('ref'), meta, {'nodes': []}, rows, inputs, None)


def candidate(fn, *, span=(-100, 700), inputs=()):
    rows = [{'t_ms': float(t), 'node': NODE, 'property': 'height', 'value': fn(t), 'source': 'sampled'}
            for t in range(*span)]
    return pack.Pack(Path('cand'), {'kind': 'candidate', 'clock': {'origin': 'pixel_onset'}, 'producer': {}},
                     {'nodes': []}, rows, list(inputs), None)


def run(ref, cand):
    differ = Differ(COMPONENT, COMPONENT.tolerances(), None)
    differ.motion('flip', ref, cand)
    return differ


class TrackedMotionTests(unittest.TestCase):
    def test_identical_candidate_is_clean(self):
        # The capture began 12 ms into the flip: t = 0 is the first changed frame.
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0)))
        self.assertEqual(d.result.findings, [])
        self.assertTrue(d.result.checks)

    def test_candidate_starting_late_is_aligned_not_judged_on_latency(self):
        # pixel_onset gives no latency: the same flip starting 300 ms later is the same flip.
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0 - 300.0)))
        self.assertEqual([f.to_json() for f in d.result.findings], [])

    def test_no_delay_or_tracking_finding_for_pixel_onset(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0 - 300.0, offset=40.0)))
        self.assertTrue(d.result.findings)
        self.assertEqual({f.kind for f in d.result.findings} - {'value', 'duration'}, set())

    def test_offset_inside_the_uncertainty_band_passes_with_the_tolerance_unchanged(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, offset=0.8 * UV)))
        self.assertEqual(d.result.findings, [])
        self.assertEqual(d.tol['motion.px'], 1.0)   # the default: nothing was widened

    def test_offset_beyond_the_band_is_judged_by_the_unchanged_tolerance(self):
        for offset, fails in ((UV + 0.9, False), (UV + 1.5, True)):
            with self.subTest(offset=offset):
                d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, offset=offset)))
                self.assertEqual(bool(d.result.findings), fails)
                for f in d.result.findings:
                    self.assertEqual(f.tolerance, 1.0)
                    self.assertAlmostEqual(abs(f.delta), offset, delta=0.3)   # reported raw, not net of the band
                    self.assertIn('+-1', f.source)                           # the uncertainty is visible

    def test_larger_reference_uncertainty_absorbs_the_same_offset(self):
        offset = UV + 1.5
        tight = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, offset=offset)))
        loose = run(reference(first=12.0, uv=3.0), candidate(lambda t: curve(t + 12.0, offset=offset)))
        self.assertTrue(tight.result.findings)
        self.assertEqual(loose.result.findings, [])
        self.assertEqual(loose.tol['motion.px'], 1.0)

    def test_wrong_duration_is_a_duration_finding(self):
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, duration=2 * DURATION)))
        self.assertEqual([f.kind for f in d.result.findings], ['duration'])
        f = d.result.findings[0]
        self.assertGreater(f.actual, f.expected)
        self.assertAlmostEqual(f.tolerance, 16.67, places=1)

    def test_duration_error_inside_the_time_uncertainty_passes(self):
        # 2 x 33.3 ms of reference time uncertainty cover a 20 ms difference.
        d = run(reference(first=12.0), candidate(lambda t: curve(t + 12.0, duration=DURATION + 20.0)))
        self.assertEqual([f for f in d.result.findings if f.kind == 'duration'], [])

    def test_candidate_that_never_moves(self):
        d = run(reference(first=12.0), candidate(lambda t: HEIGHT[0]))
        self.assertEqual([f.kind for f in d.result.findings], ['value'])
        self.assertIn('never does', d.result.findings[0].message)

    def test_missing_series(self):
        cand = candidate(lambda t: curve(t))
        cand.motion[:] = []
        d = run(reference(), cand)
        self.assertEqual([f.kind for f in d.result.findings], ['missing_series'])

    def test_rest_noise_is_not_motion(self):
        # A tracker's jitter at rest must not start the transition: the reference rests at 210 +- 1
        # for three samples before the flip.
        ref = reference(first=12.0)
        rest = [{'t_ms': -100.0 + 33.3 * i, 'node': NODE, 'property': 'height', 'value': 210.0 + n,
                 'source': 'tracked', 'uncertainty_ms': INTERVAL, 'uncertainty': UV}
                for i, n in enumerate((0.0, 0.9, -0.8))]
        ref.motion[:0] = rest
        d = run(ref, candidate(lambda t: curve(t + 12.0)))
        self.assertEqual(d.result.findings, [])


class InjectionTests(unittest.TestCase):
    """An injection origin keeps latency: t = 0 is the host's injection time."""

    def ref(self):
        # Pointer down at 0, up at 50; the flip starts 120 ms after the release.
        return reference('injection', with_input=True, delay=170.0)

    def test_identical_candidate_is_clean(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0), span=(-60, 700)))
        self.assertEqual(d.result.findings, [])

    def test_late_start_is_a_delay_finding(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0 + 150.0), span=(-60, 700)))
        self.assertEqual([f.kind for f in d.result.findings], ['delay'])
        f = d.result.findings[0]
        self.assertAlmostEqual(f.delta, 150.0, delta=5.0)
        self.assertAlmostEqual(f.tolerance, 16.67, places=1)

    def test_start_within_the_time_uncertainty_is_not_a_delay_finding(self):
        d = run(self.ref(), candidate(lambda t: curve(t, delay=170.0 + 20.0), span=(-60, 700)))
        self.assertEqual([f for f in d.result.findings if f.kind == 'delay'], [])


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

    def test_tracked_pack_refuses_a_probe_component(self):
        toggle = components.load('toggle-switch')
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ToolError) as ctx:
                native.tracked_pack(toggle, 'x', Path(tmp) / 'o', origin='injection', platform='p', tree={}, motion=[],
                                    frames={})
            self.assertEqual(ctx.exception.code, 'usage')


if __name__ == '__main__':
    unittest.main()
