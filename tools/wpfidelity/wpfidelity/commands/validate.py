"""validate: check a pack directory against the reference pack schema."""
from . import not_implemented

HELP = 'Validate a reference or candidate pack against the pack schema.'


def configure(parser):
    parser.add_argument('pack', help='path to a pack directory (<component>/<scenario>/)')


def run(args):
    not_implemented('validate', 71)
