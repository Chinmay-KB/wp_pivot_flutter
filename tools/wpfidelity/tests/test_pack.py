"""Pack schema, validator and canonical writer (#71)."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from wpfidelity import pack, schema
from wpfidelity.cli import run

TOOL = Path(__file__).resolve().parents[1]
EXAMPLE = TOOL / 'schema' / 'examples' / 'toggle-switch' / 'tiny_tap'


def rewrite_json(path: Path, mutate):
    data = json.loads(path.read_text(encoding='utf-8'))
    mutate(data)
    path.write_text(pack.dumps(data), encoding='utf-8', newline='\n')


def rehash(directory: Path):
    """Update pack.json hashes after a deliberate edit, so only the edit is wrong."""
    meta = json.loads((directory / 'pack.json').read_text(encoding='utf-8'))
    for name in list(meta['files']):
        if (directory / name).is_file():
            meta['files'][name] = pack.sha256_file(directory / name)
    (directory / 'pack.json').write_text(pack.dumps(meta), encoding='utf-8', newline='\n')


class ExamplePackTests(unittest.TestCase):
    def test_checked_in_example_is_valid(self):
        problems, notes = pack.validate(EXAMPLE)
        self.assertEqual(problems, [], [str(p) for p in problems])
        self.assertEqual([n['code'] for n in notes], ['frames_unavailable'])

    def test_example_is_reproducible_byte_for_byte(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location('make_tiny', TOOL / 'schema' / 'examples' / 'make_tiny.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / 'tiny_tap'
            pack.write(out, module.META, module.TREE, module.MOTION, module.INPUTS, module.FRAMES)
            for name in ('pack.json', 'tree.json', 'motion.jsonl', 'inputs.jsonl', 'frames.json'):
                self.assertEqual((out / name).read_bytes(), (EXAMPLE / name).read_bytes(), name)

    def test_generated_schemas_are_up_to_date(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location('generate', TOOL / 'schema' / 'generate.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for name in module.SCHEMAS:
            on_disk = (TOOL / 'schema' / f'{name}.schema.json').read_text(encoding='utf-8')
            self.assertEqual(on_disk, module.render(name), f'{name}.schema.json is stale; run schema/generate.py')

    def test_validate_command(self):
        obj, code = run(['validate', str(EXAMPLE)])
        self.assertEqual((code, obj['valid']), (0, True))


class MalformedPackTests(unittest.TestCase):
    """Each variant breaks exactly one rule and must be rejected."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name) / 'tiny_tap'
        shutil.copytree(EXAMPLE, self.dir)

    def tearDown(self):
        self.tmp.cleanup()

    def assertRejected(self, fragment):
        problems, _ = pack.validate(self.dir)
        text = '\n'.join(str(p) for p in problems)
        self.assertTrue(problems, 'expected the pack to be rejected')
        self.assertIn(fragment, text)

    def test_missing_required_pack_field(self):
        rewrite_json(self.dir / 'pack.json', lambda d: d.pop('theme'))
        self.assertRejected("missing required 'theme'")

    def test_tampered_file_breaks_hash(self):
        with open(self.dir / 'tree.json', 'a', encoding='utf-8', newline='\n') as f:
            f.write(' ')
        self.assertRejected('sha256 does not match')

    def test_unlisted_file(self):
        (self.dir / 'stray.txt').write_text('x', encoding='utf-8')
        self.assertRejected('not listed in pack.json')

    def test_bad_colour_format(self):
        rewrite_json(self.dir / 'tree.json', lambda d: d['nodes'][1].__setitem__('background', '#3b5fff'))
        rehash(self.dir)
        self.assertRejected('does not match')

    def test_duplicate_node_id(self):
        rewrite_json(self.dir / 'tree.json', lambda d: d['nodes'][1].__setitem__('id', 'wifi.thumb'))
        rehash(self.dir)
        self.assertRejected("duplicate node id 'wifi.thumb'")

    def test_motion_references_unknown_node(self):
        lines = (self.dir / 'motion.jsonl').read_text(encoding='utf-8').replace('wifi.thumb', 'wifi.knob', 1)
        (self.dir / 'motion.jsonl').write_text(lines, encoding='utf-8', newline='\n')
        rehash(self.dir)
        self.assertRejected("unknown node 'wifi.knob'")

    def test_motion_rows_out_of_order(self):
        lines = (self.dir / 'motion.jsonl').read_text(encoding='utf-8').splitlines()
        lines[1], lines[2] = lines[2], lines[1]
        (self.dir / 'motion.jsonl').write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
        rehash(self.dir)
        self.assertRejected('sorted by t_ms')

    def test_motion_row_bad_source(self):
        lines = (self.dir / 'motion.jsonl').read_text(encoding='utf-8').replace('"measured"', '"guessed"', 1)
        (self.dir / 'motion.jsonl').write_text(lines, encoding='utf-8', newline='\n')
        rehash(self.dir)
        self.assertRejected("'guessed' not one of")

    def test_reference_pack_cannot_hold_flutter_samples(self):
        lines = (self.dir / 'motion.jsonl').read_text(encoding='utf-8').replace('"measured"', '"sampled"', 1)
        (self.dir / 'motion.jsonl').write_text(lines, encoding='utf-8', newline='\n')
        rehash(self.dir)
        self.assertRejected('cannot contain Flutter-sampled rows')

    def test_clock_origin_not_at_first_down(self):
        text = (self.dir / 'inputs.jsonl').read_text(encoding='utf-8').replace('"t_ms":0.0', '"t_ms":3.0', 1)
        (self.dir / 'inputs.jsonl').write_text(text, encoding='utf-8', newline='\n')
        rehash(self.dir)
        self.assertRejected('first down event must be at t_ms 0')

    def test_invalid_json_line(self):
        with open(self.dir / 'motion.jsonl', 'a', encoding='utf-8', newline='\n') as f:
            f.write('{not json}\n')
        rehash(self.dir)
        self.assertRejected('invalid JSON')

    def test_scenario_must_match_directory(self):
        renamed = self.dir.with_name('other')
        self.dir.rename(renamed)
        self.dir = renamed
        self.assertRejected("directory is 'other'")

    def test_validate_command_exit_1_with_problems(self):
        rewrite_json(self.dir / 'pack.json', lambda d: d.pop('theme'))
        obj, code = run(['validate', str(self.dir)])
        self.assertEqual(code, 1)
        self.assertFalse(obj['valid'])
        self.assertTrue(obj['problems'])


class CanonicalTests(unittest.TestCase):
    def test_rounding_and_negative_zero(self):
        self.assertEqual(pack.canonical({'a': [1.23456789, -0.00001]}), {'a': [1.2346, 0.0]})

    def test_nan_rejected(self):
        with self.assertRaises(ValueError):
            pack.canonical(float('nan'))


class MiniSchemaTests(unittest.TestCase):
    def test_bool_is_not_a_number(self):
        self.assertTrue(schema.errors(True, {'type': 'number'}))

    def test_unknown_keyword_is_refused(self):
        with self.assertRaises(ValueError):
            schema.errors(1, {'oneOf': []})

    def test_component_maps_are_valid(self):
        for path in (TOOL / 'components').glob('*/map.json'):
            with self.subTest(component=path.parent.name):
                self.assertEqual(pack.validate_map(json.loads(path.read_text(encoding='utf-8'))), [])


if __name__ == '__main__':
    unittest.main()
