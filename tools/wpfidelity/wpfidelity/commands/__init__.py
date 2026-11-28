"""One module per CLI command. Each exposes HELP, configure(parser) and run(args)."""
from __future__ import annotations

from ..errors import ToolError
from ..findings import DEFAULT_MAX_FINDINGS

TARGETS = ('tester', 'chrome', 'all')


def not_implemented(command: str, issue: int):
    raise ToolError('not_implemented', f'`{command}` is not implemented yet (tracked in #{issue}).', issue=issue)


def add_component(parser, allow_all: bool = False):
    if allow_all:
        parser.add_argument('component', nargs='?', help='component id, for example toggle-switch')
        parser.add_argument('--all', action='store_true', help='every component with a pack')
    else:
        parser.add_argument('component', help='component id, for example toggle-switch')


def require_component(args) -> list[str] | None:
    """Return None for --all, else [component]. Exactly one form must be used."""
    if getattr(args, 'all', False) == bool(args.component):
        raise ToolError('usage', 'Give exactly one of COMPONENT or --all.')
    return None if args.all else [args.component]


def add_scenario(parser):
    parser.add_argument('--scenario', action='append', metavar='ID',
                        help='limit to this scenario (repeatable); default every scenario with a pack')


def add_target(parser):
    parser.add_argument('--target', choices=TARGETS, default='tester',
                        help='Flutter render target (default tester)')


def add_max_findings(parser):
    parser.add_argument('--max-findings', type=int, default=DEFAULT_MAX_FINDINGS, metavar='N',
                        help=f'cap on findings returned (default {DEFAULT_MAX_FINDINGS})')
