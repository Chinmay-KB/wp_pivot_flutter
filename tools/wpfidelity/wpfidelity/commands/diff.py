"""diff: compare a candidate pack with the reference pack and source spec."""
from . import add_component, add_max_findings, add_scenario, add_target, not_implemented

HELP = 'Compare a candidate pack against the reference pack and spec; return ranked findings.'


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    add_target(parser)
    add_max_findings(parser)
    parser.add_argument('--candidate', help='candidate pack root from `render` (default: render now)')
    parser.add_argument('--pixels', choices=('auto', 'on', 'off'), default='auto', help='pixel diff (auto: when frames exist)')


def run(args):
    not_implemented('diff', 79)
