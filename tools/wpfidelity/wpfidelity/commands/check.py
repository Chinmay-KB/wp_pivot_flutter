"""check: render + diff (+ pixel diff); the command an agent loops on."""
from . import add_component, add_max_findings, add_scenario, add_target, not_implemented, require_component

HELP = 'Render, diff and pixel-diff; exit 0 when every finding is within tolerance, 1 otherwise.'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser, allow_all=True)
    add_scenario(parser)
    add_target(parser)
    add_max_findings(parser)
    parser.add_argument('--baseline', metavar='GIT_REF', help='also check GIT_REF and report only findings that changed')


def run(args):
    require_component(args)
    not_implemented('check', 81)
