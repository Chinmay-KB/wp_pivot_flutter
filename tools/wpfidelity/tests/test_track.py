"""`wpfidelity track` (#128): forward model, features, fitter, evidence rules, gate 1 and the gate-2 hook."""
import json
import math
import tempfile
import unittest
from pathlib import Path

from wpfidelity import easing, track
from wpfidelity.errors import ToolError

try:
    from PIL import Image
    from wpfidelity import track_synth as ts
except ImportError:  # pragma: no cover
    Image = None

TOOL_DIR = Path(__file__).resolve().parents[1]
FLIP_FAMILIES = ['ExponentialEase/EaseInOut', 'SineEase/EaseInOut']
SLIDE_FAMILIES = ['ExponentialEase/EaseOut', 'linear']


class EasingFamilyTests(unittest.TestCase):
    def test_fast_easings_match_the_silverlight_port(self):
        vectors = json.loads((TOOL_DIR / 'easing_vectors.json').read_text(encoding='utf-8'))
        checked = 0
        for v in vectors:
            if v['type'] in ('ElasticEase', 'BounceEase'):
                continue
            fam = track.family(f"{v['type']}/{v['mode']}")
            p = [v['params'][n] for n in fam.params]
            for t, want in v['points']:
                self.assertAlmostEqual(fam(t, p), want, places=12, msg=f"{fam.name} {p} t={t}")
                checked += 1
        self.assertGreater(checked, 300)

    def test_fixed_parameter_kinds_use_the_port(self):
        fam = track.family('ElasticEase/EaseOut')
        self.assertEqual(fam.params, ())
        for t in (0.1, 0.5, 0.9):
            self.assertAlmostEqual(fam(t, []), easing.ease('ElasticEase', t, 'EaseOut'), places=12)

    def test_cubic_bezier(self):
        fam = track.family('cubic-bezier')
        self.assertEqual(fam(0.0, (0.25, 0.1, 0.25, 1.0)), 0.0)
        self.assertEqual(fam(1.0, (0.25, 0.1, 0.25, 1.0)), 1.0)
        self.assertAlmostEqual(fam(0.5, (0.0, 0.0, 1.0, 1.0)), 0.5, places=9)   # symmetric: linear-ish at 0.5
        self.assertAlmostEqual(fam(0.5, (0.25, 0.1, 0.25, 1.0)), 0.8024033877399112, places=6)  # CSS `ease`

    def test_progress_is_clamped_and_described(self):
        fam = track.family('ExponentialEase/EaseOut')
        self.assertEqual(fam(-1.0, [6.0]), 0.0)
        self.assertEqual(fam(2.0, [6.0]), 1.0)
        self.assertEqual(fam.describe([6.0]), {'type': 'ExponentialEase', 'mode': 'EaseOut', 'Exponent': 6.0})
        self.assertAlmostEqual(easing.from_spec(fam.describe([6.0]))(0.3), fam(0.3, [6.0]), places=12)

    def test_unknown_family_is_a_usage_error(self):
        with self.assertRaises(ToolError) as cm:
            track.family('WobbleEase/EaseOut')
        self.assertEqual(cm.exception.code, 'usage')


class ForwardModelTests(unittest.TestCase):
    def test_rest_and_half_turn(self):
        self.assertEqual(track.flip_edges(0, 10, 100, 80, 0.5, 1 / 500), (10.0, 110.0, 80.0, 80.0))
        u, lo, wu, wl = track.flip_edges(180, 10, 100, 80, 0.5, 1 / 500)
        self.assertAlmostEqual(u, 10.0)
        self.assertAlmostEqual(lo, 110.0)
        self.assertAlmostEqual(wu, 80.0)

    def test_orthographic_height_is_cos(self):
        for th in (10, 45, 80, 100, 170):
            u, lo, wu, wl = track.flip_edges(th, 0, 100, 80, 0.5, 0.0)
            self.assertAlmostEqual(lo - u, 100 * abs(math.cos(math.radians(th))), places=9)
            self.assertAlmostEqual(wu, 80.0)

    def test_perspective_tips_the_top_away_for_positive_theta(self):
        u, lo, wu, wl = track.flip_edges(30, 0, 100, 80, 0.5, 1 / 400)
        self.assertLess(wu, 80.0)
        self.assertGreater(wl, 80.0)
        # material top edge projected: y_a + r cos(theta) / (1 - k r sin(theta)) with r = -50
        self.assertAlmostEqual(u, 50 - 50 * math.cos(math.radians(30)) / (1 + 50 / 400 * math.sin(math.radians(30))))

    def test_screen_order_is_kept_past_90(self):
        u, lo, wu, wl = track.flip_edges(120, 0, 100, 80, 0.5, 1 / 400)
        self.assertLess(u, lo)
        self.assertEqual(track.visible_face(89.9), 'front')
        self.assertEqual(track.visible_face(90.1), 'back')

    def test_slide_is_clipped_to_the_tile(self):
        self.assertEqual(track.slide_front(0.5, 100, 0, 100), 50)
        self.assertEqual(track.slide_front(1.5, 100, 0, 100), 0)


@unittest.skipIf(Image is None, 'Pillow not installed')
class FeatureTests(unittest.TestCase):
    """Extraction against the forward model on rendered marker frames (RGB565, downscale, blur)."""

    @classmethod
    def setUpClass(cls):
        cls.flat = ts.Renderer(8)
        cls.art = ts.Renderer(8, mode='art')

    def _flip(self, renderer, theta, profile):
        p = ts.PROFILES[profile]
        s = p['scale']
        img = ts.degrade(renderer.flip(theta, 700.0), p)
        rest = ts.degrade(renderer.flip(0.0, 700.0), p)
        region = (0, 0, img.width, img.height)
        band = track.band_for(track.rest_extent(rest, region))
        feats = track.extract_flip(img, region, band)
        tx, ty, tw, th = ts.TILE
        want = track.flip_edges(theta, (ty - ts.REGION[1]) * s, th * s, tw * s, 0.5, 1 / (700 * s))
        return feats, want

    def test_flip_edges_subpixel(self):
        # Measured: <= 0.09 px without scaling; <= 0.3 px through the 0.75x area scaler and 0.6 px blur.
        for profile, tol in (('emulator', 0.1), ('lumia', 0.35)):
            for theta in (0, 10, 45, 80, 88, 92, 135, 170, 180):
                feats, want = self._flip(self.flat, theta, profile)
                for key, w in zip(('upper', 'lower', 'w_upper', 'w_lower'), want):
                    if feats[key] is not None:
                        with self.subTest(profile=profile, theta=theta, key=key):
                            self.assertAlmostEqual(feats[key], w, delta=tol)
                with self.subTest(profile=profile, theta=theta, key='face'):
                    self.assertEqual(feats['face'], track.visible_face(theta))

    def test_art_and_flat_renders_measure_the_same(self):
        for theta in (20, 70, 110, 160):
            a, _ = self._flip(self.art, theta, 'lumia')
            f, _ = self._flip(self.flat, theta, 'lumia')
            for key in ('upper', 'lower', 'w_upper', 'w_lower'):
                with self.subTest(theta=theta, key=key):
                    self.assertAlmostEqual(a[key], f[key], delta=0.05)
            self.assertEqual(a['face'], f['face'])

    def test_thin_face_reports_height_only(self):
        feats, want = self._flip(self.flat, 89.9, 'emulator')
        self.assertIsNone(feats['upper'])
        self.assertAlmostEqual(feats['height'], want[1] - want[0], delta=0.1)

    def test_slide_front_height(self):
        for profile in ('emulator', 'lumia'):
            p = ts.PROFILES[profile]
            region = (0, 0, int(ts.REGION[2] * p['scale']), int(ts.REGION[3] * p['scale']))
            rest = ts.degrade(self.flat.slide(ts.TILE[3]), p)
            band = track.band_for(track.rest_extent(rest, region))
            for fh in (173, 120.3, 50.7, 3.2, 0):
                feats = track.extract_slide(ts.degrade(self.flat.slide(fh), p), region, band)
                with self.subTest(profile=profile, front=fh):
                    self.assertAlmostEqual(feats['front'], fh * p['scale'], delta=0.05)
                    self.assertAlmostEqual(feats['height'], ts.TILE[3] * p['scale'], delta=0.05)

    def test_region_outside_frame_is_config_invalid(self):
        img = Image.new('RGB', (50, 50))
        with self.assertRaises(ToolError) as cm:
            track.extract_flip(img, (100, 100, 20, 20), (0, 10))
        self.assertEqual(cm.exception.code, 'config_invalid')


_CACHE = {}


def _fit_model(kind, profile='lumia', seed=1, families=None, mutate=None, repeats=4, **spec_over):
    """Fit forward-model observations (no rendering). Unmutated fits are cached across tests."""
    key = (kind, profile, seed, tuple(families or ()), repeats, tuple(sorted(spec_over.items())))
    if mutate is None and key in _CACHE:
        return _CACHE[key]
    obs, truth, spec = ts.model_capture(kind, profile, seed, repeats=repeats)
    if mutate:
        obs = mutate(obs)
    spec = track.TrackSpec.from_json(dict(spec, families=families or ([truth['family']]), **spec_over))
    out = track.fit_track(obs, spec), truth, spec
    if mutate is None:
        _CACHE[key] = out
    return out


# The base flip fit shared by several tests: truth family plus a wrong one, Lumia timing.
BASE = dict(families=['ExponentialEase/EaseInOut', 'SineEase/EaseInOut'], t0_kind='pixel_onset')


@unittest.skipIf(Image is None, 'Pillow not installed')
class FitterTests(unittest.TestCase):
    """The fitter on exact forward-model edges with 0.05 px noise (no rendering)."""

    def test_flip_recovers_duration_easing_and_depth(self):
        rep, truth, _ = _fit_model('flip', **BASE)
        fit = rep['_fit']
        self.assertEqual(rep['best']['clock'], 'vsync')
        self.assertAlmostEqual(fit.shared['T'], truth['duration_ms'], delta=2.0)
        self.assertAlmostEqual(fit.shared['Exponent'], truth['params'][0], delta=0.05)
        self.assertAlmostEqual(rep['best']['perspective']['d_px'], truth['d'], delta=10.0)
        self.assertLess(rep['best']['rms_px'], 0.1)
        self.assertTrue(rep['acceptance']['passed'], rep['acceptance'])
        self.assertEqual(rep['holdout'][0]['id'], 'r03')
        json.dumps(track.public(rep), allow_nan=False)

    def test_slide_recovers_duration(self):
        rep, truth, _ = _fit_model('slide', profile='emulator')
        tfit = ts._truth_fit('slide', truth)
        # EaseOut at 20 fps: T trades against the exponent in the flat tail (measured 10.7 ms off with 0.05 px
        # noise, formal +-2.6 ms); the time to 90 % progress is well conditioned.
        self.assertAlmostEqual(rep['best']['t90_ms'], track.progress_time(tfit, 0.9), delta=1.0)
        self.assertAlmostEqual(rep['_fit'].shared['T'], truth['duration_ms'], delta=15.0)
        self.assertLess(rep['best']['rms_px'], 0.1)

    def test_t0_is_the_host_onset_plus_capture_latency(self):
        rep, truth, _ = _fit_model('flip', profile='emulator')
        for e in rep['repeats']:
            tr = next(r for r in truth['repeats'] if r['id'] == e['id'])
            self.assertAlmostEqual(e['t0_ms'], tr['t0_capture_ms'], delta=5.0)

    def test_continuous_clock_on_continuous_capture(self):
        obs, truth, spec = ts.model_capture('flip', 'lumia', 2, repeats=4, clock='continuous', timestamp_sigma_ms=0.0)
        rep = track.fit_track(obs, track.TrackSpec.from_json(dict(spec, clock='continuous', families=[truth['family']])))
        self.assertEqual(rep['best']['clock'], 'continuous')
        self.assertAlmostEqual(rep['_fit'].shared['T'], truth['duration_ms'], delta=1.0)
        self.assertLess(rep['best']['rms_px'], 0.1)

    def test_wrong_family_fits_worse_and_fails_acceptance(self):
        rep, truth, _ = _fit_model('flip', **BASE)
        fams = {f['family']: f for f in rep['families']}
        self.assertEqual(rep['best']['family'], 'ExponentialEase/EaseInOut')
        self.assertGreater(fams['SineEase/EaseInOut']['rms_px'], 5 * fams['ExponentialEase/EaseInOut']['rms_px'])
        wrong, _, _ = _fit_model('flip', families=['linear'])
        self.assertFalse(wrong['acceptance']['passed'])

    def test_gap_in_motion_window_rejects_the_repeat(self):
        def drop(obs):
            r02 = [o for o in obs if o.repeat == 'r02']
            on, st, _ = track.onset_settle(r02, 'flip', 1.0)
            mid = (on + st) / 2
            return [o for o in obs if not (o.repeat == 'r02' and mid - 30 < o.t_ms < mid + 30)]

        rep, truth, _ = _fit_model('flip', mutate=drop)
        r02 = next(e for e in rep['repeats'] if e['id'] == 'r02')
        self.assertTrue(r02['rejected'])
        self.assertIn('gap', r02['reason'])
        self.assertAlmostEqual(rep['_fit'].shared['T'], truth['duration_ms'], delta=2.0)

    def test_broken_and_unreadable_frames_are_flagged(self):
        def corrupt(obs):
            r01 = [o for o in obs if o.repeat == 'r01' and o.upper is not None and o.upper > 20]
            r01[len(r01) // 2].upper += 12.0   # a torn frame: one edge from another time
            obs[3].problem = 'unreadable: test'
            return obs

        rep, truth, _ = _fit_model('flip', mutate=corrupt)
        reasons = [f['reason'] for f in rep['frames']['flagged']]
        self.assertEqual(len(reasons), 2, reasons)
        self.assertIn('unreadable: test', reasons)
        self.assertTrue(any('outlier' in r for r in reasons))
        self.assertFalse(rep['acceptance']['passed'])   # max_flagged_frames defaults to 0
        self.assertAlmostEqual(rep['_fit'].shared['T'], truth['duration_ms'], delta=2.0)
        self.assertLess(rep['best']['max_px'], 0.5)

    def test_low_frame_rate_is_not_timing_qualified(self):
        rep, _, _ = _fit_model('slide', profile='emulator')
        self.assertFalse(rep['capture']['timing_qualified'])
        self.assertIn('timing_unqualified', [n['code'] for n in rep['notes']])

    def test_row_hints_for_tracked_rows(self):
        rep, _, _ = _fit_model('flip', **BASE)
        hints = rep['row_hints']
        self.assertEqual(hints['source'], 'tracked')
        self.assertFalse(hints['latency_claimed'])
        self.assertAlmostEqual(hints['uncertainty_ms'], rep['capture']['median_interval_ms'])

    def test_clock_check_agrees_with_the_tick_period(self):
        rep, _, _ = _fit_model('flip', **BASE)
        cc = rep['clock_check']
        self.assertTrue(cc['consistent'], cc)
        self.assertAlmostEqual(cc['period_implied_ms'], ts.P, delta=3 * cc['period_uncertainty_ms'] + 0.05)

    def test_wrong_tick_period_is_caught(self):
        # Timestamps only pick ticks, so a wrong period rescales T silently; the clock check must catch it.
        # Measured 1-sigma of the implied period: ~0.6% at 47 fps, ~0.9% at 20 fps (4 repeats), so a 1% error
        # is below detection from one capture; 5% is caught.
        rep, truth, _ = _fit_model('flip', frame_period_ms=ts.P * 1.05)
        self.assertFalse(rep['clock_check']['consistent'], rep['clock_check'])
        self.assertFalse(rep['acceptance']['passed'])

    def test_continuous_content_fitted_as_vsync_fails(self):
        obs, truth, spec = ts.model_capture('flip', 'lumia', 3, repeats=4, clock='continuous')
        rep = track.fit_track(obs, track.TrackSpec.from_json(dict(spec, families=[truth['family']])))
        self.assertFalse(rep['acceptance']['passed'], rep['best'])

    def test_missing_holdout_fails_acceptance(self):
        rep, _, _ = _fit_model('flip', holdout=())
        self.assertEqual(rep['holdout'], [])
        self.assertFalse(rep['acceptance']['passed'])
        self.assertTrue(any('held-out' in r for r in rep['acceptance']['reasons']))

    def test_spec_validation(self):
        for bad in ({'kind': 'spin', 'region': [0, 0, 1, 1]}, {'kind': 'flip'},
                    {'kind': 'flip', 'region': [0, 0, 1, 1], 'bogus': 1},
                    {'kind': 'flip', 'region': [0, 0, 1, 1], 't0_kind': 'whenever'}):
            with self.subTest(spec=bad), self.assertRaises(ToolError) as cm:
                track.TrackSpec.from_json(bad)
            self.assertEqual(cm.exception.code, 'config_invalid')
        spec = track.TrackSpec.from_json({'kind': 'flip', 'region': [0, 0, 1, 1], 'acceptance': {'rms_px': 0.5}})
        self.assertEqual(spec.rms_px, 0.5)


@unittest.skipIf(Image is None, 'Pillow not installed')
class Gate2HookTests(unittest.TestCase):
    """compare_to_probe on a synthetic probe: guest clock = host clock - offset."""

    def _probe(self, truth, offset, duration=None):
        fam = track.family(truth['family'])
        T = duration or truth['duration_ms']
        probe = {}
        for r in truth['repeats']:
            guest_t0 = r['t0_ms'] - offset
            probe[r['id']] = [(guest_t0 + r['phase_ms'] + n * ts.P,
                               truth['start'] + (truth['end'] - truth['start']) * fam((r['phase_ms'] + n * ts.P) / T,
                                                                                      truth['params']))
                              for n in range(-5, int(T / ts.P) + 5)]
        return probe

    def test_recovers_clock_offset_and_passes(self):
        rep, truth, spec = _fit_model('flip', **BASE)
        out = track.compare_to_probe(rep, spec, self._probe(truth, offset=1234.5), tol_ms=5.0)
        latency = ts.PROFILES['lumia']['latency_ms']
        self.assertTrue(out['passed'], out)
        # The tracker's t0 includes capture latency, so the measured offset is offset + latency.
        self.assertAlmostEqual(out['clock_offset_mean_ms'], 1234.5 + latency, delta=4.0)
        self.assertLess(out['clock_offset_jitter_ms'], 3.0)
        self.assertLess(abs(out['duration_error_ms']), 2.0)
        json.dumps(out, allow_nan=False)

    def test_wrong_probe_duration_fails(self):
        rep, truth, spec = _fit_model('flip', **BASE)
        out = track.compare_to_probe(rep, spec, self._probe(truth, offset=0.0, duration=470.0), tol_ms=5.0)
        self.assertFalse(out['passed'])
        self.assertLess(out['duration_error_ms'], -40.0)


@unittest.skipIf(Image is None, 'Pillow not installed')
class Gate1EndToEndTests(unittest.TestCase):
    """Gate 1, one seed, from rendered frames: the thresholds in track_synth.GATE1."""

    def test_flip_lumia(self):
        c = ts.gate1_case('flip', 'lumia', 1, families=FLIP_FAMILIES, repeats=4)
        self.assertTrue(c['family_recovered'])
        self.assertLessEqual(abs(c['duration_error_ms']), ts.GATE1['duration_ms']['lumia'])
        self.assertLessEqual(abs(c['span_10_90_error_ms']), ts.GATE1['span_10_90_ms']['lumia'])
        self.assertTrue(c['clock_check']['consistent'], c['clock_check'])
        self.assertLessEqual(c['trajectory_max_px'], ts.GATE1['trajectory_max_px'])
        self.assertLessEqual(c['rms_px'], ts.GATE1['rms_px'])
        self.assertTrue(c['acceptance_passed'], c['acceptance_reasons'])
        fams = {f['family']: f for f in c['_report']['families']}
        self.assertGreater(fams['SineEase/EaseInOut']['rms_px'], 5 * fams['ExponentialEase/EaseInOut']['rms_px'])

    def test_slide_emulator(self):
        c = ts.gate1_case('slide', 'emulator', 1, families=SLIDE_FAMILIES, repeats=4)
        self.assertTrue(c['family_recovered'])
        self.assertLessEqual(abs(c['duration_error_ms']), ts.GATE1['duration_ms']['emulator'])
        self.assertLessEqual(abs(c['span_10_90_error_ms']), ts.GATE1['span_10_90_ms']['emulator'])
        self.assertLessEqual(c['trajectory_max_px'], ts.GATE1['trajectory_max_px'])
        self.assertTrue(c['acceptance_passed'], c['acceptance_reasons'])


@unittest.skipIf(Image is None, "Pillow not installed")
class Gate1SummaryTests(unittest.TestCase):
    def _case(self, **over):
        c = {'kind': 'flip', 'profile': 'lumia', 'seed': 1, 'fps': 47.0, 'family_recovered': True,
             'duration_error_ms': 1.0, 't50_error_ms': 0.5, 't90_error_ms': 0.5, 'span_10_90_error_ms': 0.2,
             'trajectory_max_px': 0.2, 'rms_px': 0.05, 'max_px': 0.2, 't0_error_ms': [1.0, -2.0],
             'acceptance_passed': True, 'acceptance_reasons': []}
        c.update(over)
        return c

    def test_signed_table_and_failures(self):
        out = ts.summarise_gate1([self._case(), self._case(seed=2, duration_error_ms=-3.0),
                                  self._case(seed=3, span_10_90_error_ms=7.5)], ['flip'], ['lumia'])
        row = out['table'][0]
        self.assertAlmostEqual(row['duration_error_ms']['mean'], -1.0 / 3, places=3)
        self.assertEqual(row['duration_error_ms']['worst_abs'], 3.0)
        self.assertFalse(out['passed'])
        self.assertEqual([f['seed'] for f in out['failures']], [3])

    def test_ungated_profile_is_reported_only(self):
        out = ts.summarise_gate1([self._case(profile='lumia-box', duration_error_ms=20.0)], ['flip'], ['lumia-box'])
        self.assertTrue(out['passed'])

    def test_seed_ranges(self):
        from wpfidelity.commands.track import _seeds
        self.assertEqual(_seeds('1-3,7'), [1, 2, 3, 7])
        with self.assertRaises(ToolError):
            _seeds('x')


@unittest.skipIf(Image is None, 'Pillow not installed')
class CommandTests(unittest.TestCase):
    def test_synth_then_fit_from_disk(self):
        from wpfidelity.cli import run
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'synth'
            obj, code = run(['track', 'synth', '--out', str(out), '--kind', 'flip', '--profile', 'emulator',
                             '--repeats', '3'])
            self.assertEqual(code, 0, obj)
            capture = out / 'flip-emulator'
            self.assertTrue((capture / 'truth.json').is_file())
            with Image.open(next((capture / 'r01').glob('*.png'))) as im:
                self.assertEqual(im.size, (480, 800))
            obj, code = run(['track', 'fit', str(capture), '--family', 'ExponentialEase/EaseInOut'])
            self.assertEqual(code, 0, obj.get('acceptance'))
            self.assertEqual(obj['command'], 'track')
            truth = json.loads((capture / 'truth.json').read_text(encoding='utf-8'))
            self.assertAlmostEqual(obj['best']['duration_ms'], truth['duration_ms'], delta=10.0)
            json.dumps(obj, allow_nan=False)
            obj, code = run(['track', 'synth', '--out', str(out)])
            self.assertEqual((code, obj['error']['code']), (2, 'usage'))   # never overwrites

    def test_fit_without_frames_is_usage_error(self):
        from wpfidelity.cli import run
        obj, code = run(['track', 'fit'])
        self.assertEqual((code, obj['error']['code']), (2, 'usage'))


if __name__ == '__main__':
    unittest.main()
