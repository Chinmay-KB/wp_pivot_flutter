"""check, list and doctor end to end on a tiny synthetic component (#81).

No emulator, no real packs and no Flutter: the component, its reference pack
and its spec live in a temp directory, and the Flutter step is faked by a
probe that reproduces the reference (optionally perturbed).
"""
import copy
import json
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from wpfidelity import config, flutter, pack
from wpfidelity.cli import run
from wpfidelity.commands import check

MAP = {'schema_version': 1, 'component': 'tiny',
       'instances': {'one': {'native': 'One', 'flutter': 'one'}},
       'parts': {'root': {'native': '.', 'flutter': 'root:', 'checks': ['bounds']},
                 'box': {'native': 'Box', 'flutter': 'key:box', 'checks': ['bounds', 'background'], 'motion': ['translate_x']}}}
TREE = {'schema_version': 1, 'nodes': [
    {'id': 'one.root', 'type': 'Grid', 'bounds': [0, 0, 200, 100], 'opacity': 1.0},
    {'id': 'one.box', 'type': 'Border', 'bounds': [10, 10, 20, 20], 'opacity': 1.0, 'background': '#FFFF0000',
     'transform': {'translate_x': 0.0}}]}


def ramp(t):
    return 0.0 if t < 70 else 50.0 if t > 120 else (t - 70) / 50 * 50.0


class TinyComponent(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        comps, packs = root / 'components', root / 'packs'
        (comps / 'tiny').mkdir(parents=True)
        (comps / 'tiny' / 'component.toml').write_text('schema_version = 1\nid = "tiny"\nfixture = "none"\n', encoding='utf-8')
        (comps / 'tiny' / 'map.json').write_text(json.dumps(MAP), encoding='utf-8')
        motion = [{'t_ms': t, 'node': 'one.box', 'property': 'translate_x', 'value': ramp(t), 'source': 'measured'}
                  for t in [x * 16.7 - 33.4 for x in range(14)]]
        inputs = [{'t_ms': 0.0, 'event': 'down', 'pointer': 0, 'x': 20.0, 'y': 20.0},
                  {'t_ms': 69.0, 'event': 'up', 'pointer': 0, 'x': 20.0, 'y': 20.0}]
        meta = {'schema_version': 1, 'kind': 'reference', 'component': 'tiny', 'scenario': 'tap',
                'viewport': {'width': 200, 'height': 100, 'device_pixel_ratio': 1}, 'theme': 'dark',
                'accent': '#FF3E65FF', 'clock': {'origin': 'first_touch_down'}, 'truncated': False, 'spec_sha256': None,
                'producer': {'tool': 'test', 'tool_version': '0', 'platform': 'synthetic', 'fixture': 'none', 'probe_version': 1}}
        pack.write(packs / 'tiny' / 'tap', meta, TREE, motion, inputs)
        data = config.load().data
        data = dict(data, paths=dict(data['paths'], components=str(comps), packs=str(packs)))
        cfg = config.Config(data=data, machine={'flutter': 'flutter', 'segoe_wp_dir': ''}, machine_source={})
        self.box_shift, self.duration = 0.0, 50.0
        self.patches = [mock.patch.object(config, 'load', return_value=cfg),
                        mock.patch.object(flutter, 'executable', return_value='flutter'),
                        mock.patch.object(flutter, 'version', return_value='0.0.0'),
                        mock.patch.object(flutter, 'run_probe', side_effect=self.fake_probe)]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def fake_probe(self, component, scenarios, raw_root, **kwargs):
        for name, ref_dir in scenarios:
            ref = pack.load(ref_dir)
            out = raw_root / name
            out.mkdir(parents=True)
            tree = copy.deepcopy(ref.tree)
            tree['nodes'][1]['bounds'][0] += self.box_shift
            (out / 'tree.json').write_text(json.dumps(tree), encoding='utf-8')
            d = self.duration
            rows = [{'t_ms': float(t), 'node': 'one.box', 'property': 'translate_x', 'source': 'sampled',
                     'value': 0.0 if t < 70 else 50.0 if t > 70 + d else (t - 70) / d * 50.0} for t in range(-34, 200)]
            (out / 'motion.jsonl').write_text(''.join(json.dumps(r) + '\n' for r in rows), encoding='utf-8')
            (out / 'inputs.jsonl').write_text((ref_dir / 'inputs.jsonl').read_text(encoding='utf-8'), encoding='utf-8')
            (out / 'render.json').write_text(json.dumps({'font': 'segoe-wp', 'frames': []}), encoding='utf-8')

    def test_check_passes_on_a_faithful_candidate(self):
        obj, code = run(['check', 'tiny'])
        self.assertEqual(code, 0, obj)
        self.assertTrue(obj['components'][0]['ok'])
        self.assertEqual(obj['findings'], [])
        self.assertIn('elapsed_ms', obj)

    def test_check_fails_with_findings_when_perturbed(self):
        self.box_shift, self.duration = 2.0, 80.0
        obj, code = run(['check', 'tiny'])
        self.assertEqual(code, 1)
        kinds = sorted((f['category'], f['kind']) for f in obj['findings'])
        self.assertEqual(kinds, [('geometry', 'value'), ('motion', 'duration')])

    def test_check_all_and_list(self):
        obj, code = run(['check', '--all'])
        self.assertEqual((code, [c['component'] for c in obj['components']]), (0, ['tiny']))
        obj, code = run(['list'])
        self.assertEqual(code, 0)
        tiny = obj['components'][0]
        self.assertEqual((tiny['component'], tiny['scenarios'][0]['id'], tiny['scenarios'][0]['pack']), ('tiny', 'tap', 'present'))

    def test_doctor_reports_commands(self):
        from wpfidelity import emulator
        with mock.patch.object(emulator, 'bridge_processes', return_value=[]):
            obj, code = run(['doctor'])
        self.assertEqual(code, 0)
        self.assertIn('check', obj['commands'])
        self.assertIn('capture', obj['commands'])
        names = {c['name'] for c in obj['checks']}
        self.assertTrue({'python', 'flutter', 'segoe_wp', 'glance', 'bridge_free'} <= names)


class BaselineTests(unittest.TestCase):
    def test_changes_classifies_added_removed_changed(self):
        def f(i, actual, delta=1.0):
            return {'id': i, 'target': 'tester', 'actual': actual, 'delta': delta, 'waived': False}
        before = {'findings': [f('a', 1), f('b', 2), f('c', 3)]}
        after = {'findings': [f('a', 1), f('b', 5, 4.0), f('d', 9)]}
        out = check.changes(before, after)
        self.assertEqual(([x['id'] for x in out['added']], [x['id'] for x in out['removed']],
                          [x['after']['id'] for x in out['changed']]), (['d'], ['c'], ['b']))
        self.assertEqual(check.changes(before, before), {'added': [], 'removed': [], 'changed': []})


if __name__ == '__main__':
    unittest.main()
