"""Tracked references and shell components: schema and validator (#124)."""
import importlib.util
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from wpfidelity import candidate, components, config, pack
from wpfidelity.errors import ToolError

from .test_pack import EXAMPLE as PROBE_EXAMPLE, rehash, rewrite_json

TOOL = Path(__file__).resolve().parents[1]
REPO = TOOL.parents[1]
TRACKED = TOOL / 'schema' / 'examples' / 'live-tile' / 'tiny_flip'


def edit_motion(directory: Path, mutate):
    """Rewrite motion.jsonl row by row (mutate(index, row) edits in place) and rehash."""
    path = directory / 'motion.jsonl'
    rows = pack.read_jsonl(path)
    for i, row in enumerate(rows):
        mutate(i, row)
    path.write_text(''.join(pack.dumps_line(r) + '\n' for r in rows), encoding='utf-8', newline='\n')
    rehash(directory)


def edit_meta(directory: Path, mutate):
    rewrite_json(directory / 'pack.json', mutate)


def write_inputs(directory: Path, rows):
    (directory / 'inputs.jsonl').write_text(''.join(pack.dumps_line(r) + '\n' for r in rows),
                                            encoding='utf-8', newline='\n')
    rehash(directory)


def first(fn):
    return lambda i, row: fn(row) if i == 0 else None


class TrackedExampleTests(unittest.TestCase):
    def test_tracked_example_is_valid(self):
        problems, notes = pack.validate(TRACKED)
        self.assertEqual(problems, [], [str(p) for p in problems])
        self.assertEqual([n['code'] for n in notes], ['frames_unavailable'])

    def test_tracked_example_is_reproducible_byte_for_byte(self):
        spec = importlib.util.spec_from_file_location('make_tiny', TOOL / 'schema' / 'examples' / 'make_tiny.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'tiny_flip'
            pack.write(out, module.TRACKED_META, module.TRACKED_TREE, module.TRACKED_MOTION, module.TRACKED_INPUTS,
                       module.TRACKED_FRAMES)
            for name in ('pack.json', 'tree.json', 'motion.jsonl', 'inputs.jsonl', 'frames.json'):
                self.assertEqual((out / name).read_bytes(), (TRACKED / name).read_bytes(), name)

    def test_existing_packs_and_examples_still_validate(self):
        dirs = sorted(p.parent for p in (REPO / 'research' / 'packs').glob('*/*/pack.json'))
        dirs += sorted(p.parent for p in (TOOL / 'schema' / 'examples').glob('*/*/pack.json'))
        self.assertGreaterEqual(len(dirs), 11)
        for directory in dirs:
            with self.subTest(pack=directory.relative_to(REPO).as_posix()):
                problems, _ = pack.validate(directory)
                self.assertEqual(problems, [], [str(p) for p in problems])

    def test_candidate_of_a_tracked_reference_validates(self):
        """A candidate copies the reference clock (pixel_onset) but has no producer method."""
        with tempfile.TemporaryDirectory() as tmp:
            raw, out = Path(tmp) / 'raw', Path(tmp) / 'cand' / 'tiny_flip'
            raw.mkdir()
            ref = pack.load(TRACKED)
            (raw / 'tree.json').write_text(json.dumps(ref.tree), encoding='utf-8')
            rows = [{'t_ms': r['t_ms'], 'node': r['node'], 'property': r['property'], 'value': r['value'],
                     'source': 'sampled'} for r in ref.motion]
            (raw / 'motion.jsonl').write_text(''.join(json.dumps(r) + '\n' for r in rows), encoding='utf-8')
            (raw / 'inputs.jsonl').write_text('', encoding='utf-8')
            (raw / 'render.json').write_text(json.dumps({'font': 'segoe-wp', 'accent': None, 'frames': []}),
                                             encoding='utf-8')
            meta = candidate.finalize(raw, TRACKED, out, target='tester', flutter_version='3.47.1')
            self.assertEqual(meta['clock']['origin'], 'pixel_onset')
            problems, _ = pack.validate(out)
            self.assertEqual(problems, [], [str(p) for p in problems])


class TrackedViolationTests(unittest.TestCase):
    """Each variant breaks exactly one tracked-pack rule and must be rejected."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.tracked = Path(self.tmp.name) / 'tracked' / 'tiny_flip'
        self.probe = Path(self.tmp.name) / 'probe' / 'tiny_tap'
        shutil.copytree(TRACKED, self.tracked)
        shutil.copytree(PROBE_EXAMPLE, self.probe)

    def tearDown(self):
        self.tmp.cleanup()

    def assertRejected(self, directory, fragment):
        problems, _ = pack.validate(directory)
        text = '\n'.join(str(p) for p in problems)
        self.assertTrue(problems, 'expected the pack to be rejected')
        self.assertIn(fragment, text)

    def assertValid(self, directory):
        problems, _ = pack.validate(directory)
        self.assertEqual(problems, [], [str(p) for p in problems])

    # ---- motion rows ------------------------------------------------------

    def test_tracked_row_needs_uncertainty_ms(self):
        edit_motion(self.tracked, first(lambda r: r.pop('uncertainty_ms')))
        self.assertRejected(self.tracked, "$.uncertainty_ms: required for a tracked row")

    def test_tracked_row_needs_uncertainty(self):
        edit_motion(self.tracked, first(lambda r: r.pop('uncertainty')))
        self.assertRejected(self.tracked, "$.uncertainty: required for a tracked row")

    def test_uncertainty_cannot_be_negative(self):
        edit_motion(self.tracked, first(lambda r: r.__setitem__('uncertainty_ms', -1.0)))
        self.assertRejected(self.tracked, '< minimum 0')

    def test_measured_row_cannot_carry_uncertainty_even_zero(self):
        for key in ('uncertainty_ms', 'uncertainty'):
            with self.subTest(key=key):
                shutil.rmtree(self.probe)
                shutil.copytree(PROBE_EXAMPLE, self.probe)
                edit_motion(self.probe, first(lambda r: r.__setitem__(key, 0.0)))
                self.assertRejected(self.probe, f'$.{key}: only tracked rows carry uncertainty')

    def test_tracked_row_in_a_probe_pack(self):
        edit_motion(self.probe, first(lambda r: r.update(source='tracked', uncertainty_ms=16.7, uncertainty=0.5)))
        self.assertRejected(self.probe, 'tracked rows need producer.method "tracked"')

    def test_measured_row_in_a_tracked_pack(self):
        edit_motion(self.tracked, first(lambda r: [r.pop('uncertainty_ms'), r.pop('uncertainty'),
                                                    r.__setitem__('source', 'measured')]))
        self.assertRejected(self.tracked, "a tracked pack has no probe, so no 'measured' rows")

    def test_tracked_colour_row(self):
        edit_motion(self.tracked, first(lambda r: r.update(property='color', value='#FF1BA1E2')))
        self.assertRejected(self.tracked, 'tracked rows cannot be color')

    # ---- pack.json ----------------------------------------------------------

    def test_probe_pack_cannot_use_tracked_origins(self):
        for origin in ('injection', 'pixel_onset'):
            with self.subTest(origin=origin):
                edit_meta(self.probe, lambda d: d['clock'].__setitem__('origin', origin))
                self.assertRejected(self.probe, f"origin '{origin}' requires producer.method \"tracked\"")

    def test_tracked_pack_cannot_use_probe_origins(self):
        for origin in ('first_touch_down', 'scene_start'):
            with self.subTest(origin=origin):
                edit_meta(self.tracked, lambda d: d['clock'].__setitem__('origin', origin))
                self.assertRejected(self.tracked, 'a tracked pack must use origin injection or pixel_onset')

    def test_unknown_origin(self):
        edit_meta(self.tracked, lambda d: d['clock'].__setitem__('origin', 'vsync'))
        self.assertRejected(self.tracked, "'vsync' not one of")

    def test_unknown_method(self):
        edit_meta(self.tracked, lambda d: d['producer'].__setitem__('method', 'guessed'))
        self.assertRejected(self.tracked, "'guessed' not one of")

    def test_tracked_pack_needs_platform(self):
        edit_meta(self.tracked, lambda d: d['producer'].pop('platform'))
        self.assertRejected(self.tracked, '$.producer.platform: required for a reference pack')

    def test_tracked_pack_has_no_probe_version(self):
        edit_meta(self.tracked, lambda d: d['producer'].__setitem__('probe_version', 1))
        self.assertRejected(self.tracked, 'a tracked pack has no probe')

    def test_tracked_pack_needs_frames(self):
        (self.tracked / 'frames.json').unlink()
        edit_meta(self.tracked, lambda d: d['files'].pop('frames.json'))
        self.assertRejected(self.tracked, 'a tracked pack must list frames.json')

    def test_probe_method_is_the_default(self):
        edit_meta(self.probe, lambda d: d['producer'].__setitem__('method', 'probe'))
        self.assertValid(self.probe)

    def test_candidate_cannot_claim_a_method(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw, out = Path(tmp) / 'raw', Path(tmp) / 'tiny_tap'
            raw.mkdir()
            ref = pack.load(PROBE_EXAMPLE)
            (raw / 'tree.json').write_text(json.dumps(ref.tree), encoding='utf-8')
            (raw / 'motion.jsonl').write_text('', encoding='utf-8')
            (raw / 'inputs.jsonl').write_text((PROBE_EXAMPLE / 'inputs.jsonl').read_text(encoding='utf-8'),
                                              encoding='utf-8')
            (raw / 'render.json').write_text(json.dumps({'font': 'segoe-wp', 'accent': None, 'frames': []}),
                                             encoding='utf-8')
            candidate.finalize(raw, PROBE_EXAMPLE, out, target='tester', flutter_version='3.47.1')
            self.assertValid(out)
            edit_meta(out, lambda d: d['producer'].__setitem__('method', 'tracked'))
            self.assertRejected(out, 'only reference packs have a method')

    # ---- injection clock ----------------------------------------------------

    def injection(self, rows):
        edit_meta(self.tracked, lambda d: d['clock'].update(origin='injection', note='host-injected tap'))
        write_inputs(self.tracked, rows)

    def test_injection_with_down_at_zero_is_valid(self):
        self.injection([{'t_ms': 0.0, 'event': 'down', 'pointer': 1, 'x': 120.0, 'y': 300.0},
                        {'t_ms': 80.0, 'event': 'up', 'pointer': 1, 'x': 120.0, 'y': 300.0}])
        self.assertValid(self.tracked)

    def test_injection_needs_a_down_event(self):
        self.injection([])
        self.assertRejected(self.tracked, 'clock origin is injection but there is no down event')

    def test_injection_down_must_be_at_zero(self):
        self.injection([{'t_ms': 5.0, 'event': 'down', 'pointer': 1, 'x': 120.0, 'y': 300.0}])
        self.assertRejected(self.tracked, 'the first down event must be at t_ms 0')


class ComponentKindTests(unittest.TestCase):
    MAP = {'schema_version': 1, 'component': 'tile',
           'instances': {'tile': {'native': 'Tile0', 'flutter': 'tile'}},
           'parts': {'front': {'native': '.', 'flutter': 'root:', 'checks': ['bounds'], 'motion': ['y', 'height']}}}

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.comps = Path(self.tmp.name) / 'components'
        data = config.load().data
        data = dict(data, paths=dict(data['paths'], components=str(self.comps), packs=str(Path(self.tmp.name) / 'packs')))
        self.cfg = config.Config(data=data, machine={}, machine_source={})

    def tearDown(self):
        self.tmp.cleanup()

    def component(self, toml):
        (self.comps / 'tile').mkdir(parents=True, exist_ok=True)
        (self.comps / 'tile' / 'component.toml').write_text(toml, encoding='utf-8')
        (self.comps / 'tile' / 'map.json').write_text(json.dumps(self.MAP), encoding='utf-8')
        return components.load('tile', self.cfg)

    def test_kind_defaults_to_probe(self):
        self.assertEqual(self.component('schema_version = 1\nid = "tile"\nfixture = "none"\n').kind, 'probe')

    def test_shell_kind_needs_no_fixture(self):
        self.assertEqual(self.component('schema_version = 1\nid = "tile"\nkind = "shell"\n').kind, 'shell')

    def test_unknown_kind_is_config_invalid(self):
        with self.assertRaises(ToolError) as ctx:
            self.component('schema_version = 1\nid = "tile"\nkind = "tracked"\n')
        self.assertEqual(ctx.exception.code, 'config_invalid')

    def test_checked_in_components_have_the_kind_their_toml_declares(self):
        import tomllib
        for cid in components.all_ids():
            with self.subTest(component=cid):
                toml = tomllib.loads((config.load().component_dir(cid) / 'component.toml').read_text(encoding='utf-8'))
                self.assertEqual(components.load(cid).kind, toml.get('kind', 'probe'))
                self.assertEqual(toml.get('kind', 'probe') == 'shell', 'fixture' not in toml)

    def test_capture_refuses_a_shell_component(self):
        from unittest import mock
        from wpfidelity.cli import run
        self.component('schema_version = 1\nid = "tile"\nkind = "shell"\n')
        with mock.patch.object(config, 'load', return_value=self.cfg):
            obj, code = run(['capture', 'tile'])
        self.assertEqual(code, 2)
        self.assertEqual(obj['error']['code'], 'usage')
        self.assertIn('shell component', obj['error']['message'])


if __name__ == '__main__':
    unittest.main()
