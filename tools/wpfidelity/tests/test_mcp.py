"""MCP adapter (#82): protocol, tool coverage, schemas against the CLI."""
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path

from wpfidelity import mcp
from wpfidelity.cli import COMMANDS, build_parser

TOOL_DIR = Path(__file__).resolve().parents[1]
REPO = TOOL_DIR.parents[1]


class ServerProcess:
    def __init__(self):
        env = dict(os.environ, PYTHONPATH=str(TOOL_DIR))
        self.proc = subprocess.Popen([sys.executable, '-m', 'wpfidelity.mcp'], cwd=REPO, env=env, stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding='utf-8')
        self.next_id = 0

    def request(self, method, params=None):
        self.next_id += 1
        self.proc.stdin.write(json.dumps({'jsonrpc': '2.0', 'id': self.next_id, 'method': method, 'params': params or {}}) + '\n')
        self.proc.stdin.flush()
        return json.loads(self.proc.stdout.readline())

    def notify(self, method):
        self.proc.stdin.write(json.dumps({'jsonrpc': '2.0', 'method': method}) + '\n')
        self.proc.stdin.flush()

    def close(self):
        self.proc.stdin.close()
        self.proc.wait(timeout=30)
        self.proc.stdout.close()
        self.proc.stderr.close()


class ProtocolTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = ServerProcess()
        cls.init = cls.server.request('initialize', {'protocolVersion': '2025-06-18', 'capabilities': {},
                                                     'clientInfo': {'name': 'test', 'version': '0'}})
        cls.server.notify('notifications/initialized')

    @classmethod
    def tearDownClass(cls):
        cls.server.close()

    def test_initialize(self):
        result = self.init['result']
        self.assertEqual(result['serverInfo']['name'], 'wpfidelity')
        self.assertIn('tools', result['capabilities'])

    def test_lists_a_tool_for_every_command(self):
        tools = self.server.request('tools/list')['result']['tools']
        names = {t['name'] for t in tools}
        self.assertEqual(names, {f'fidelity_{c}' for c in COMMANDS})
        for t in tools:
            self.assertEqual(t['inputSchema']['type'], 'object')
            self.assertTrue(t['description'])
        self.assertIn('emulator', next(t for t in tools if t['name'] == 'fidelity_capture')['description'])

    def test_call_returns_the_cli_json_unchanged(self):
        response = self.server.request('tools/call', {'name': 'fidelity_list', 'arguments': {'component': 'toggle-switch'}})
        result = response['result']
        self.assertFalse(result['isError'])
        body = json.loads(result['content'][0]['text'])
        self.assertEqual((body['command'], body['ok']), ('list', True))
        self.assertEqual(result['structuredContent'], body)

    def test_tool_error_is_flagged(self):
        result = self.server.request('tools/call', {'name': 'fidelity_check', 'arguments': {'component': 'nope'}})['result']
        self.assertTrue(result['isError'])
        self.assertEqual(json.loads(result['content'][0]['text'])['error']['code'], 'unknown_component')

    def test_bad_arguments_and_unknown_tool_are_protocol_errors(self):
        self.assertEqual(self.server.request('tools/call', {'name': 'nope', 'arguments': {}})['error']['code'], -32602)
        r = self.server.request('tools/call', {'name': 'fidelity_explain', 'arguments': {}})
        self.assertEqual(r['error']['code'], -32602)
        self.assertEqual(self.server.request('frobnicate')['error']['code'], -32601)


class SchemaTests(unittest.TestCase):
    def test_every_schema_property_is_a_cli_option(self):
        parser = build_parser()
        sub = next(a for a in parser._actions if a.dest == 'command')
        for tool, (command, _, props, _) in mcp.TOOLS.items():
            cmd_parser = sub.choices[command]
            dests = {a.dest for a in cmd_parser._actions}
            for prop in props:
                if (command, prop) == ('study', 'args'):
                    continue  # passed after `--` as argparse REMAINDER
                with self.subTest(tool=tool, prop=prop):
                    self.assertIn(prop, dests)

    def test_argv_building(self):
        self.assertEqual(mcp.argv_for('fidelity_check', {'component': 'toggle-switch', 'scenario': ['a', 'b'], 'max_findings': 3}),
                         ['check', 'toggle-switch', '--scenario', 'a', '--scenario', 'b', '--max-findings', '3'])
        self.assertEqual(mcp.argv_for('fidelity_check', {'all': True}), ['check', '--all'])
        self.assertEqual(mcp.argv_for('fidelity_golden', {'action': 'check', 'component': 'x'}), ['golden', 'check', 'x'])
        self.assertEqual(mcp.argv_for('fidelity_study', {'action': 'run', 'study': 'launcher', 'script': 'analyze.py',
                                                         'python': 'py', 'args': ['--help']}),
                         ['study', '--python', 'py', 'run', 'launcher', 'analyze.py', '--', '--help'])
        with self.assertRaises(ValueError):
            mcp.argv_for('fidelity_check', {'bogus': 1})

    def test_images_are_attached_when_small(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            png = Path(tmp) / 'a.png'
            png.write_bytes(b'\x89PNG small')
            result = mcp.tool_result({'images': {'native': str(png)}}, 0)
        self.assertEqual([c['type'] for c in result['content']], ['text', 'image'])

    def test_mcp_json_points_at_the_module(self):
        config = json.loads((REPO / '.mcp.json').read_text(encoding='utf-8'))
        server = config['mcpServers']['wpfidelity']
        self.assertEqual(server['args'], ['-m', 'wpfidelity.mcp'])


if __name__ == '__main__':
    unittest.main()
