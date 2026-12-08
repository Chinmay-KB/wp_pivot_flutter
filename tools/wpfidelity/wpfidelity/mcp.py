"""MCP server adapter (#82): `python -m wpfidelity.mcp` (stdio).

Exposes one tool per CLI command. Each tool runs the CLI in a subprocess and
returns its JSON envelope unchanged as text content; image files named in the
output are additionally returned as image content when small enough. The
adapter has no fidelity logic of its own. Standard library only: the
protocol is newline-delimited JSON-RPC 2.0 over stdin/stdout.
"""
from __future__ import annotations

import base64
import json
import os
import subprocess
import sys
from pathlib import Path

from . import __version__
from .cli import COMMANDS

PROTOCOL_VERSION = '2025-06-18'
TOOL_DIR = Path(__file__).resolve().parents[1]
REPO = TOOL_DIR.parents[1]
MAX_IMAGE_BYTES = 512 * 1024
MAX_IMAGES = 6

S = {'type': 'string'}
COMPONENT = {'type': 'string', 'description': 'component id, for example toggle-switch'}
SCENARIOS = {'type': 'array', 'items': S, 'description': 'limit to these scenario ids (default: all with packs)'}
TARGET = {'type': 'string', 'enum': ['tester', 'chrome', 'all'], 'description': 'Flutter render target (default tester)'}
MAX_FINDINGS = {'type': 'integer', 'minimum': 1, 'description': 'cap on findings returned (default 10)'}

# name -> (CLI command, description, properties, required)
TOOLS = {
    'fidelity_doctor': ('doctor', 'Report what this machine can run: Flutter, Segoe WP, WP SDK, MSBuild, Glance, emulator, '
                        'packs. Run first in a new environment; read `commands` to see which tools will work.',
                        {'probe_emulator': {'type': 'boolean', 'description': 'briefly attach to the emulator to confirm it is ready'}},
                        []),
    'fidelity_list': ('list', 'List components, scenarios, reference pack status (present/stale/missing), frames and tolerances.',
                      {'component': COMPONENT}, []),
    'fidelity_check': ('check', 'The fix loop command. Render the Flutter widget, compare it with the native reference '
                       '(structure, geometry, motion, colour, text, pixels) and return ranked findings. ok=true when every '
                       'finding is within tolerance. Use baseline to see only findings a change introduced or removed. '
                       'No emulator needed.',
                       {'component': COMPONENT, 'all': {'type': 'boolean'}, 'scenario': SCENARIOS, 'target': TARGET,
                        'max_findings': MAX_FINDINGS, 'baseline': {'type': 'string', 'description': 'git ref to compare against'}},
                       []),
    'fidelity_explain': ('explain', 'Explain one finding id from fidelity_check: enlarged native/Flutter/difference crops, the '
                         'source spec value with provenance, and the Dart file and line to change.',
                         {'finding_id': {'type': 'string', 'description': 'component/scenario/node/property[#kind]'},
                          'target': TARGET, 'candidate': {'type': 'string', 'description': 'reuse a render output'}},
                         ['finding_id']),
    'fidelity_diff': ('diff', 'Like fidelity_check for one component, with an optional existing candidate from fidelity_render.',
                      {'component': COMPONENT, 'scenario': SCENARIOS, 'target': TARGET, 'max_findings': MAX_FINDINGS,
                       'candidate': {'type': 'string'}, 'pixels': {'type': 'string', 'enum': ['auto', 'on', 'off']}},
                      ['component']),
    'fidelity_render': ('render', 'Render the Flutter scene against the reference timeline and return the candidate pack path.',
                        {'component': COMPONENT, 'scenario': SCENARIOS, 'target': TARGET}, ['component']),
    'fidelity_capture': ('capture', 'Capture native reference packs on the Windows Phone emulator. NEEDS Windows, the WP SDK, '
                         'Glance and a running emulator, and only one emulator user at a time. Rarely needed: packs are in git.',
                         {'component': COMPONENT, 'scenario': SCENARIOS, 'repeat': {'type': 'integer', 'minimum': 1},
                          'replace': {'type': 'boolean'}, 'glance_app': S},
                         ['component']),
    'fidelity_spec': ('spec', 'Re-extract expected values (spec.json) from Toolkit and SDK XAML for a component.',
                      {'component': COMPONENT}, ['component']),
    'fidelity_validate': ('validate', 'Validate a pack directory against the pack schema.',
                          {'pack': {'type': 'string', 'description': 'pack directory'}}, ['pack']),
    'fidelity_golden': ('golden', "Check or update Flutter's own regression goldens (not the native reference).",
                        {'action': {'type': 'string', 'enum': ['check', 'update']}, 'component': COMPONENT,
                         'all': {'type': 'boolean'}, 'target': TARGET, 'reason': S}, ['action']),
    'fidelity_study': ('study', 'Evidence-study tools behind the published research (tools/wpfidelity/studies): '
                       'action list, run (a study script with args) or test (its unit tests).',
                       {'action': {'type': 'string', 'enum': ['list', 'run', 'test']}, 'study': S, 'script': S,
                        'python': {'type': 'string', 'description': 'interpreter with the study dependencies'},
                        'args': {'type': 'array', 'items': S, 'description': 'arguments passed to the script'}},
                       ['action']),
    'fidelity_score': ('score', 'Deterministic fidelity score per category, component and package.',
                       {'component': COMPONENT, 'all': {'type': 'boolean'}, 'target': TARGET,
                        'baseline': {'type': 'string'}}, []),
    'fidelity_track': ('track', 'Shell motion tracker (#128): action fit (fit duration, easing and perspective to tile '
                       'edges in captured frames; frames_dir with frames.json and spec.json; ok=true when the pixel '
                       'residual passes acceptance), synth (write synthetic gate-1 captures to out) or gate1 (run '
                       'validation gate 1 on synthetic captures; slow). No emulator needed.',
                       {'action': {'type': 'string', 'enum': ['fit', 'synth', 'gate1']},
                        'frames_dir': {'type': 'string', 'description': 'fit: directory with frames.json'},
                        'spec': {'type': 'string', 'description': 'fit: track spec JSON (default frames_dir/spec.json)'},
                        'out': {'type': 'string', 'description': 'synth: output directory (must not exist)'},
                        'kind': {'type': 'string', 'enum': ['flip', 'slide', 'all']},
                        'profile': {'type': 'string', 'description': 'emulator, lumia, lumia-box or all'},
                        'seeds': {'type': 'string', 'description': 'gate1: e.g. 1-10'}},
                       ['action']),
}
FLAGS = {'all': '--all', 'scenario': '--scenario', 'target': '--target', 'max_findings': '--max-findings',
         'baseline': '--baseline', 'candidate': '--candidate', 'pixels': '--pixels', 'repeat': '--repeat',
         'replace': '--replace', 'glance_app': '--glance-app', 'python': '--python', 'probe_emulator': '--probe-emulator', 'reason': '--reason',
         'spec': '--spec', 'out': '--out', 'kind': '--kind', 'profile': '--profile', 'seeds': '--seeds'}
POSITIONAL = {'doctor': [], 'list': ['component'], 'check': ['component'], 'explain': ['finding_id'],
              'diff': ['component'], 'render': ['component'], 'capture': ['component'], 'spec': ['component'],
              'validate': ['pack'], 'golden': ['action', 'component'], 'score': ['component'],
              'study': ['action', 'study', 'script'], 'track': ['action', 'frames_dir']}


def argv_for(tool: str, arguments: dict) -> list[str]:
    command, _, props, required = TOOLS[tool]
    missing = [r for r in required if r not in arguments]
    if missing:
        raise ValueError(f'missing required argument(s) {missing}')
    unknown = set(arguments) - set(props)
    if unknown:
        raise ValueError(f'unknown argument(s) {sorted(unknown)}')
    argv = [command]
    if command == 'study' and arguments.get('python'):
        argv += ['--python', str(arguments['python'])]  # before the positionals: the script's args take the rest
    for name in POSITIONAL[command]:
        if arguments.get(name) is not None:
            argv.append(str(arguments[name]))
    for name, value in arguments.items():
        if name in POSITIONAL[command] or value is None or (command == 'study' and name in ('args', 'python')):
            continue
        flag = FLAGS[name]
        if isinstance(value, bool):
            if value:
                argv.append(flag)
        elif isinstance(value, list):
            for item in value:
                argv += [flag, str(item)]
        else:
            argv += [flag, str(value)]
    if command == 'study' and arguments.get('args'):
        argv += ['--', *map(str, arguments['args'])]
    return argv


def run_cli(argv: list[str]) -> tuple[dict, int]:
    env = dict(os.environ, PYTHONPATH=str(TOOL_DIR) + os.pathsep + os.environ.get('PYTHONPATH', ''))
    result = subprocess.run([sys.executable, '-m', 'wpfidelity', *argv], cwd=REPO, env=env, capture_output=True,
                            text=True, encoding='utf-8', errors='replace', timeout=3600)
    try:
        return json.loads(result.stdout), result.returncode
    except json.JSONDecodeError:
        return {'ok': False, 'error': {'code': 'internal_error', 'message': 'CLI did not print JSON',
                                       'details': {'stderr_tail': result.stderr.splitlines()[-20:]}}}, 2


def image_paths(obj) -> list[str]:
    found = []

    def walk(v):
        if isinstance(v, dict):
            for x in v.values():
                walk(x)
        elif isinstance(v, list):
            for x in v:
                walk(x)
        elif isinstance(v, str) and v.lower().endswith('.png') and os.path.isabs(v):
            found.append(v)
    walk(obj)
    return list(dict.fromkeys(found))


def tool_result(output: dict, code: int) -> dict:
    content = [{'type': 'text', 'text': json.dumps(output, ensure_ascii=False)}]
    for path in image_paths(output)[:MAX_IMAGES]:
        p = Path(path)
        if p.is_file() and p.stat().st_size <= MAX_IMAGE_BYTES:
            content.append({'type': 'image', 'mimeType': 'image/png', 'data': base64.b64encode(p.read_bytes()).decode()})
    # Exit 1 (fidelity failures) is a successful tool call; only exit 2 is a tool error.
    return {'content': content, 'isError': code == 2, 'structuredContent': output}


def tools_list() -> list[dict]:
    out = []
    for name, (_, description, props, required) in TOOLS.items():
        out.append({'name': name, 'description': description,
                    'inputSchema': {'type': 'object', 'properties': props, 'required': required, 'additionalProperties': False}})
    return out


def handle(message: dict) -> dict | None:
    method, mid = message.get('method'), message.get('id')
    if mid is None:
        return None  # notification (for example notifications/initialized)
    try:
        if method == 'initialize':
            result = {'protocolVersion': message.get('params', {}).get('protocolVersion', PROTOCOL_VERSION),
                      'capabilities': {'tools': {'listChanged': False}},
                      'serverInfo': {'name': 'wpfidelity', 'version': __version__},
                      'instructions': 'Fidelity testbench for wp_pivot_flutter. Loop: fidelity_check -> read the top findings -> '
                                      'fidelity_explain if needed -> change the widget -> fidelity_check. See AGENTS.md.'}
        elif method == 'ping':
            result = {}
        elif method == 'tools/list':
            result = {'tools': tools_list()}
        elif method == 'tools/call':
            params = message.get('params', {})
            name = params.get('name')
            if name not in TOOLS:
                return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32602, 'message': f'unknown tool {name!r}'}}
            try:
                argv = argv_for(name, params.get('arguments') or {})
            except ValueError as exc:
                return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32602, 'message': str(exc)}}
            result = tool_result(*run_cli(argv))
        else:
            return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32601, 'message': f'method not found: {method}'}}
    except Exception as exc:  # noqa: BLE001 - never kill the server
        return {'jsonrpc': '2.0', 'id': mid, 'error': {'code': -32603, 'message': f'{type(exc).__name__}: {exc}'}}
    return {'jsonrpc': '2.0', 'id': mid, 'result': result}


def serve(stdin=None, stdout=None):
    stdin = stdin or sys.stdin
    stdout = stdout or sys.stdout
    for line in stdin:
        if not line.strip():
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            response = {'jsonrpc': '2.0', 'id': None, 'error': {'code': -32700, 'message': 'parse error'}}
        else:
            response = handle(message)
        if response is not None:
            stdout.write(json.dumps(response) + '\n')
            stdout.flush()


assert {cmd for cmd, *_ in TOOLS.values()} == set(COMMANDS), 'every CLI command needs an MCP tool'

if __name__ == '__main__':
    if hasattr(sys.stdin, 'reconfigure'):
        sys.stdin.reconfigure(encoding='utf-8')
        sys.stdout.reconfigure(encoding='utf-8')
    serve()
