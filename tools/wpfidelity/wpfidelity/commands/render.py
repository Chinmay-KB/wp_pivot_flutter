"""render: run the Flutter probe against a reference pack and return the candidate pack path."""
from . import add_component, add_scenario, add_target, not_implemented

HELP = 'Render the Flutter scene against the reference pack timeline and write a candidate pack.'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    add_target(parser)
    parser.add_argument('--out', help='directory for the candidate pack (must not exist); default a fresh temp dir')


def run(args):
    not_implemented('render', 78)
