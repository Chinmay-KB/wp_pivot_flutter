"""list: components, scenarios and pack status."""
from . import not_implemented

HELP = 'List components, scenarios, pack status and tolerance summary.'


def configure(parser):
    parser.add_argument('component', nargs='?', help='limit to one component')


def run(args):
    not_implemented('list', 81)
