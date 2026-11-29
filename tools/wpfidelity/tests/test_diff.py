"""Structured diff (#79) on synthetic candidates built from the real reference packs."""
import math
import copy
import json
import tempfile
import unittest
from pathlib import Path

from wpfidelity import components, diff, motion, pack
from wpfidelity.cli import run
from wpfidelity.commands import diff as diff_cmd

COMPONENT = components.load('toggle-switch')
# The emulator drag packs cannot show native drag motion (see the waiver in
# components/toggle-switch/tolerances.toml), so the synthetic diff tests use
# the tap scenarios; `check` still compares all four.
SCENARIOS = [p.name for p in COMPONENT.scenario_dirs() if 'drag' not in p.name]


def candidate_from_reference(ref_dir: Path, out: Path, *, tree_edit=None, motion_edit=None, font='segoe-wp'):
    """A candidate that reproduces the reference exactly, optionally perturbed.

    Motion is resampled on a 1 ms grid (as the Flutter probe does) by linear
    interpolation of the reference, which is exact for the linear native ramp.
    """
    ref = pack.load(ref_dir)
    tree = copy.deepcopy(ref.tree)
    tree.pop('unmapped', None)
    if tree_edit:
        tree_edit(tree)
    rows = []
    times = sorted({r['t_ms'] for r in ref.motion})
    grid = [times[0] + i for i in range(int(times[-1] - times[0]) + 1)]
    for node, prop in motion.keys(ref.motion):
        s = motion.series(ref.motion, node, prop)
        f = (motion_edit or stretch_duration(None))(ref, node, prop, s)
        for t in sorted(set(grid) | set(times)):
            rows.append({'t_ms': t, 'node': node, 'property': prop, 'value': f(t), 'source': 'sampled'})
    present = {n['id'] for n in tree['nodes']}
    rows = [r for r in rows if r['node'] in present]  # like the probe: no samples for nodes it cannot find
    meta = {k: ref.meta[k] for k in ('schema_version', 'component', 'scenario', 'viewport', 'theme', 'accent', 'clock')}
    meta.update(kind='candidate', truncated=False, spec_sha256=ref.meta.get('spec_sha256'),
                producer={'tool': 'test', 'tool_version': '0', 'target': 'tester', 'flutter': 'x', 'font': font})
    pack.write(out / ref_dir.name, meta, tree, rows, ref.inputs)


def stretch_duration(new_ms):
    """Motion edit: every free-running transition becomes a linear ramp from its
    native onset lasting new_ms (None: the native duration), i.e. the true curve
    the sparse native samples come from, as a densely sampled candidate sees it."""
    def edit(ref, node, prop, s):
        ups = sorted(i['t_ms'] for i in ref.inputs if i['event'] == 'up')
        segs = []
        for lo, hi, _, _ in diff.segments(ups)[1:]:
            seg = [p for p in s if lo <= p[0] < hi]
            o, e = motion.onset(seg), motion.settle(seg)
            if o is not None and e is not None:
                segs.append((o, e, seg[0][1], seg[-1][1]))

        def f(t):
            for o, e, a, b in segs:
                d = (e - o) if new_ms is None else new_ms
                if o - 20 <= t <= o:
                    return a
                if o <= t <= o + d:
                    return a + (b - a) * (t - o) / d
                if o + d < t <= e + 40:
                    return b
            return motion.value_at(s, t)
        return f
    return edit


def run_diff(root: Path, max_findings=50):
    return diff_cmd.diff_fields(COMPONENT, root, SCENARIOS, 'tester', max_findings)


class SegmentTests(unittest.TestCase):
    def test_one_press_is_driven_then_free(self):
        lb = diff.RELEASE_LOOKBACK_MS
        self.assertEqual(diff.segments([100.0], [0.0]),
                         [(-math.inf, 100 - lb, None, True), (100 - lb, math.inf, 100.0, False)])

    def test_a_second_press_is_driven_again(self):
        # Two swipes (#113): the second is input-driven, not a free-running transition.
        lb = diff.RELEASE_LOOKBACK_MS
        self.assertEqual(diff.segments([100.0, 300.0], [0.0, 150.0]), [
            (-math.inf, 100 - lb, None, True),
            (100 - lb, 150.0, 100.0, False),
            (150.0, 300 - lb, None, True),
            (300 - lb, math.inf, 300.0, False),
        ])


class DiffTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def build(self, **kwargs):
        for name in SCENARIOS:
            candidate_from_reference(COMPONENT.packs_dir / name, self.root, **kwargs)
        return run_diff(self.root)

    def test_identical_candidate_has_zero_findings(self):
        out = self.build()
        self.assertTrue(out['ok'], json.dumps(out['findings'], indent=1)[:3000])
        self.assertEqual(out['counts']['total'], 0)
        self.assertGreater(out['checks']['total'], 200)
        self.assertEqual(out['checks']['passed'], out['checks']['total'])

    def test_three_perturbations_give_exactly_three_findings(self):
        def tree_edit(tree):
            for n in tree['nodes']:
                if n['id'].endswith(('.thumb', '.thumb_center')):
                    n['bounds'][0] += 2
                if n['id'].endswith('.header') and n['opacity'] > 0.999:
                    n['text']['foreground'] = '#FFA6A6A6'

        out = self.build(tree_edit=tree_edit, motion_edit=stretch_duration(80.0))
        found = sorted((f['category'], f['kind'], f['property']) for f in out['findings'])
        self.assertEqual(found, [('colour', 'value', 'foreground'), ('geometry', 'value', 'x'), ('motion', 'duration', 'translate_x')],
                         json.dumps(out['findings'], indent=1)[:4000])
        by_kind = {f['kind'] if f['category'] == 'motion' else f['category']: f for f in out['findings']}
        self.assertEqual(by_kind['geometry']['delta'], 2.0)
        self.assertIn('thumb', by_kind['geometry']['node'])
        self.assertAlmostEqual(by_kind['duration']['delta'], 30.0, delta=2.0)
        self.assertIn('spec says 50 ms', by_kind['duration']['hint'])
        self.assertTrue(by_kind['colour']['node'].endswith('.header'))
        self.assertEqual(out['findings'][0]['category'], 'geometry', 'ranked by category')

    def test_wrong_easing_is_a_value_finding_with_hint(self):
        import math

        def expo(ref, node, prop, s):
            base = stretch_duration(50.0)(ref, node, prop, s)
            ups = sorted(i['t_ms'] for i in ref.inputs if i['event'] == 'up')
            segs = []
            for lo, hi, _, _ in diff.segments(ups)[1:]:
                seg = [p for p in s if lo <= p[0] < hi]
                o = motion.onset(seg)
                if o is not None:
                    segs.append((o, seg[0][1], seg[-1][1]))

            def f(t):
                for o, a, b in segs:
                    if o <= t <= o + 50:
                        p = (1 - math.exp(-6 * (t - o) / 50)) / (1 - math.exp(-6))
                        return a + (b - a) * p
                return base(t)
            return f
        out = self.build(motion_edit=expo)
        motion_findings = [f for f in out['findings'] if f['category'] == 'motion']
        self.assertEqual(len(motion_findings), 1, motion_findings)
        self.assertEqual(motion_findings[0]['kind'], 'value')
        self.assertIn('ExponentialEase out (exponent 6)', motion_findings[0]['hint'])
        self.assertIn('spec says linear', motion_findings[0]['hint'])

    def test_missing_node_is_a_structure_finding(self):
        out = self.build(tree_edit=lambda t: t['nodes'].remove(next(n for n in t['nodes'] if n['id'] == 'wifi.thumb')))
        self.assertEqual(out['findings'][0]['category'], 'structure')
        self.assertEqual(out['findings'][0]['kind'], 'missing_node')

    def test_fields_missing_from_the_candidate_are_findings(self):
        def edit(tree):
            for n in tree['nodes']:
                if n['id'] == 'wifi.track':
                    n.pop('background')
                if n['id'] == 'wifi.header':
                    n.pop('text')
        out = self.build(tree_edit=edit)
        found = sorted((f['kind'], f['node'], f['property']) for f in out['findings'])
        self.assertEqual(found, [('missing_field', 'wifi.header', 'text'), ('missing_field', 'wifi.track', 'background')])

    def test_a_missing_node_scores_zero_for_all_its_checks(self):
        from wpfidelity import scoring
        def drop(tree):
            tree['nodes'] = [n for n in tree['nodes'] if n['id'] != 'wifi.header']
        def shift(tree):
            for n in tree['nodes']:
                if n['id'] == 'wifi.header':
                    n['bounds'][0] += 3
        broken = self.build(tree_edit=drop)['score']['raw']
        self.tearDown(); self.setUp()
        wrong = self.build(tree_edit=shift)['score']['raw']
        self.assertLess(broken, wrong, 'losing a node must never score better than measuring it wrong')

    def test_disabled_opacity_is_one_colour_finding(self):
        def edit(tree):
            for n in tree['nodes']:
                if n['id'] == 'disabled.track':
                    n['opacity'] = 1.0
        out = self.build(tree_edit=edit)
        self.assertEqual([(f['category'], f['node']) for f in out['findings']], [('colour', 'disabled.track')])

    def test_text_findings_are_unverified_without_segoe(self):
        def edit(tree):
            for n in tree['nodes']:
                if n['id'].endswith('.header'):
                    n['text']['baseline'] += 3
        out = self.build(tree_edit=edit, font='selawik-fallback')
        self.assertTrue(out['ok'])
        self.assertGreater(out['counts']['unverified'], 0)
        self.assertIn('text_unverified', [n['code'] for n in out['notes']])

    def test_waiver_excuses_a_finding(self):
        from wpfidelity import tolerances
        differ_tol = tolerances.parse('[[waivers]]\nnode = "*.thumb*"\nproperty = "x"\nreason = "test"\n')
        original = COMPONENT.tolerances
        COMPONENT.tolerances = lambda: differ_tol
        try:
            def edit(tree):
                for n in tree['nodes']:
                    if n['id'].endswith(('.thumb', '.thumb_center')):
                        n['bounds'][0] += 2
            out = self.build(tree_edit=edit)
        finally:
            COMPONENT.tolerances = original
        self.assertTrue(out['ok'])
        self.assertEqual(out['counts']['waived'], 1)

    def test_reference_disagreeing_with_spec_is_flagged(self):
        spec = json.loads(COMPONENT.spec_path.read_text(encoding='utf-8'))
        for v in spec['values']:
            if v['part'] == 'thumb' and v['property'] == 'width':
                v['value'] = 30.0
        differ = diff.Differ(COMPONENT, COMPONENT.tolerances(), spec)
        differ.reference_vs_spec('wifi_tap', pack.load(COMPONENT.packs_dir / 'wifi_tap'))
        kinds = {(f.kind, f.property) for f in differ.result.findings}
        self.assertEqual(kinds, {('reference_disagrees', 'width')})

    def test_cli_diff_with_candidate(self):
        for name in SCENARIOS:
            candidate_from_reference(COMPONENT.packs_dir / name, self.root)
        scenario_args = [a for name in SCENARIOS for a in ('--scenario', name)]
        obj, code = run(['diff', 'toggle-switch', '--candidate', str(self.root), '--pixels', 'off', *scenario_args])
        self.assertEqual(code, 0, obj)
        obj, code = run(['diff', 'toggle-switch', '--candidate', str(self.root / 'nope')])
        self.assertEqual((code, obj['error']['code']), (2, 'pack_missing'))


class HelperTests(unittest.TestCase):
    def test_apparent_colour(self):
        self.assertEqual(diff.apparent('#99FFFFFF', 1.0, '#FF000000'), '#FF999999')
        self.assertEqual(diff.apparent('#FFFFFFFF', 0.3, '#FF000000'), '#FF4C4C4C')  # truncation, as Silverlight
        self.assertEqual(diff.apparent('#FFFFFFFF', 76 / 255, '#FF000000'), '#FF4C4C4C')

    def test_font_normalisation(self):
        self.assertEqual(diff.normalize_font('Segoe WP Light', 400), ('Segoe WP', 300))
        self.assertEqual(diff.normalize_font('Segoe WP Semilight', 400), ('Segoe WP', 350))
        self.assertEqual(diff.normalize_font('Segoe WP', 400), ('Segoe WP', 400))


if __name__ == '__main__':
    unittest.main()
