"""Command-line entry point. Implements the envelope in CONTRACT.md.

stdout carries exactly one JSON object; logs go to stderr. Exit codes:
0 success / within tolerance, 1 fidelity failures, 2 tool or environment error.
"""
from __future__ import annotations

import argparse
import importlib
import json
import logging
import sys
import time
import traceback

from . import OUTPUT_SCHEMA_VERSION, __version__
from .errors import EXIT_FIDELITY, EXIT_OK, EXIT_TOOL, ToolError

log = logging.getLogger('wpfidelity')

# Command name -> module under wpfidelity.commands. Order is the help order.
COMMANDS = {
    'doctor': 'doctor',
    'list': 'list_cmd',
    'validate': 'validate',
    'spec': 'spec',
    'capture': 'capture',
    'render': 'render',
    'diff': 'diff',
    'check': 'check',
    'explain': 'explain',
    'golden': 'golden',
    'score': 'score',
    'study': 'study',
    'track': 'track',
}


class _Parser(argparse.ArgumentParser):
    """argparse that reports usage errors through the JSON envelope."""

    def error(self, message):
        raise ToolError('usage', message, usage=self.format_usage().strip())

    def _print_message(self, message, file=None):
        # --help and --version print before exiting; keep stdout for the envelope.
        self._captured = getattr(self, '_captured', '') + (message or '')

    def exit(self, status=0, message=None):
        if status:
            raise ToolError('usage', (message or '').strip() or 'invalid arguments')
        raise _HelpExit(getattr(self, '_captured', '') + (message or ''))


class _HelpExit(Exception):
    pass


def build_parser() -> argparse.ArgumentParser:
    parser = _Parser(prog='wpfidelity', description='Fidelity testbench for wp_pivot_flutter. See tools/wpfidelity/CONTRACT.md.')
    parser.add_argument('-v', '--verbose', action='store_true', help='debug logging on stderr')
    parser.add_argument('--version', action='version', version=__version__)
    sub = parser.add_subparsers(dest='command', metavar='COMMAND', parser_class=_Parser)
    for name, module_name in COMMANDS.items():
        module = importlib.import_module(f'.commands.{module_name}', __package__)
        command_parser = sub.add_parser(name, help=module.HELP, description=module.HELP)
        module.configure(command_parser)
        command_parser.set_defaults(_module=module)
    return parser


def envelope(command: str | None, ok: bool, fields: dict | None = None, error: ToolError | None = None) -> dict:
    out = {'schema_version': OUTPUT_SCHEMA_VERSION, 'command': command, 'ok': ok, 'tool_version': __version__}
    if fields:
        out.update(fields)
    if error is not None:
        out['error'] = error.to_json()
    out.setdefault('notes', [])
    return out


def emit(obj: dict, stream=None) -> None:
    stream = stream or sys.stdout
    stream.write(json.dumps(obj, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    stream.flush()


def run(argv: list[str] | None = None) -> tuple[dict, int]:
    """Parse and execute. Returns (json_object, exit_code); never raises."""
    command = None
    try:
        parser = build_parser()
        try:
            args = parser.parse_args(argv)
        except _HelpExit as shown:
            return envelope(None, True, {'help': str(shown)}), EXIT_OK
        logging.basicConfig(stream=sys.stderr, level=logging.DEBUG if args.verbose else logging.INFO,
                            format='wpfidelity: %(message)s')
        command = args.command
        if command is None:
            raise ToolError('usage', 'No command given.', commands=list(COMMANDS))
        started = time.perf_counter()
        fields = args._module.run(args)
        fields = dict(fields or {})
        ok = bool(fields.pop('ok', True))
        if getattr(args._module, 'REPORTS_ELAPSED', False):
            fields['elapsed_ms'] = round((time.perf_counter() - started) * 1000, 1)
        return envelope(command, ok, fields), EXIT_OK if ok else EXIT_FIDELITY
    except ToolError as exc:
        return envelope(command, False, error=exc), EXIT_TOOL
    except KeyboardInterrupt:
        return envelope(command, False, error=ToolError('interrupted', 'Interrupted.')), EXIT_TOOL
    except Exception as exc:  # noqa: BLE001 - every failure must still be one JSON object
        tail = traceback.format_exc().splitlines()[-12:]
        return envelope(command, False, error=ToolError('internal_error', f'{type(exc).__name__}: {exc}', traceback=tail)), EXIT_TOOL


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    obj, code = run(argv)
    emit(obj)
    return code
