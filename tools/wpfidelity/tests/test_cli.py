"""Output envelope and exit codes (CONTRACT.md)."""
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path

from wpfidelity import OUTPUT_SCHEMA_VERSION
from wpfidelity.cli import COMMANDS, run

TOOL_DIR = Path(__file__).resolve().parents[1]
REPO = TOOL_DIR.parents[1]

# Minimal valid argv per command, used to prove every command parses and
# answers with one envelope. Each must be cheap and side-effect free (fail fast
# on an unknown component or scenario rather than rendering or capturing).
ARGV = {
    'doctor': ['doctor'],
    'list': ['list'],
    'validate': ['validate', 'nonexistent-pack-dir'],
    'spec': ['spec', 'no-such-component'],
    'capture': ['capture', 'no-such-component'],
    'render': ['render', 'toggle-switch', '--scenario', 'no_such_scenario'],
    'diff': ['diff', 'toggle-switch', '--candidate', 'no-such-dir'],
    'check': ['check', 'no-such-component'],
    'explain': ['explain', 'toggle-switch/wifi_tap/wifi.thumb/x', '--candidate', 'no-such-dir'],
    'golden': ['golden', 'check', 'no-such-component'],
    'score': ['score', 'no-such-component'],
    'study': ['study', 'list'],
    'track': ['track', 'fit', 'no-such-frames-dir'],
}


def assert_envelope(test, obj, command):
    test.assertEqual(obj['schema_version'], OUTPUT_SCHEMA_VERSION)
    test.assertEqual(obj['command'], command)
    test.assertIsInstance(obj['ok'], bool)
    test.assertIsInstance(obj['notes'], list)
    json.dumps(obj, allow_nan=False)  # serialisable, no NaN


class EnvelopeTests(unittest.TestCase):
    def test_every_command_has_an_argv_fixture(self):
        self.assertEqual(set(ARGV), set(COMMANDS))

    def test_every_command_returns_one_wellformed_object(self):
        from unittest import mock
        from wpfidelity import emulator
        with mock.patch.object(emulator, 'bridge_processes', return_value=[]):
            self._every_command()

    def _every_command(self):
        for name, argv in ARGV.items():
            with self.subTest(command=name):
                obj, code = run(argv)
                assert_envelope(self, obj, name)
                self.assertIn(code, (0, 1, 2))
                if code == 2:
                    self.assertFalse(obj['ok'])
                    self.assertIn('code', obj['error'])
                    self.assertIn('message', obj['error'])
                else:
                    self.assertNotIn('error', obj)
                    self.assertEqual(obj['ok'], code == 0)

    def test_usage_error_is_json_with_exit_2(self):
        obj, code = run(['diff'])
        self.assertEqual(code, 2)
        self.assertEqual(obj['error']['code'], 'usage')

    def test_unknown_command_is_json_with_exit_2(self):
        obj, code = run(['frobnicate'])
        self.assertEqual(code, 2)
        self.assertEqual(obj['error']['code'], 'usage')

    def test_no_command_is_usage_error(self):
        obj, code = run([])
        self.assertEqual((code, obj['error']['code']), (2, 'usage'))

    def test_component_or_all_is_exclusive(self):
        for argv in (['check'], ['check', 'toggle-switch', '--all']):
            obj, code = run(argv)
            self.assertEqual((code, obj['error']['code']), (2, 'usage'), argv)

    def test_help_is_json_with_exit_0(self):
        obj, code = run(['--help'])
        self.assertEqual(code, 0)
        self.assertIn('usage', obj['help'])

    def test_fidelity_failure_maps_to_exit_1(self):
        from wpfidelity.commands import check
        original = check.run
        check.run = lambda args: {'ok': False, 'summary': {}}
        try:
            obj, code = run(['check', 'toggle-switch'])
        finally:
            check.run = original
        self.assertEqual((code, obj['ok']), (1, False))
        self.assertIn('elapsed_ms', obj)

    def test_unexpected_exception_is_internal_error(self):
        from wpfidelity.commands import list_cmd
        original = list_cmd.run
        list_cmd.run = lambda args: 1 / 0
        try:
            obj, code = run(['list'])
        finally:
            list_cmd.run = original
        self.assertEqual((code, obj['error']['code']), (2, 'internal_error'))
        self.assertTrue(obj['error']['details']['traceback'])


class ProcessTests(unittest.TestCase):
    """The real process: stdout is exactly one JSON document, logs on stderr."""

    def test_python_dash_m_prints_one_json_object(self):
        env = dict(os.environ, PYTHONPATH=str(TOOL_DIR))
        result = subprocess.run([sys.executable, '-m', 'wpfidelity', 'frobnicate'], cwd=REPO, env=env,
                                capture_output=True, text=True, encoding='utf-8', timeout=60)
        self.assertEqual(result.returncode, 2)
        obj = json.loads(result.stdout)
        assert_envelope(self, obj, None)


if __name__ == '__main__':
    unittest.main()
