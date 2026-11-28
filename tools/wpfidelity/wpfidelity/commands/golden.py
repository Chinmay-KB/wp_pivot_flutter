"""golden: Flutter regression goldens (stills, frame strips, numeric data)."""
from . import add_component, add_target, not_implemented, require_component

HELP = 'Check or update the Flutter regression goldens (not the native reference).'


def configure(parser):
    parser.add_argument('action', choices=('check', 'update'))
    add_component(parser, allow_all=True)
    add_target(parser)
    parser.add_argument('--reason', help='required for update: why the rendering is meant to change')


def run(args):
    require_component(args)
    not_implemented('golden', 88)
