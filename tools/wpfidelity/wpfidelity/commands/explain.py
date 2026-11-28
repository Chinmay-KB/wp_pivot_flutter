"""explain: everything needed to act on one finding."""
from . import add_target, not_implemented

HELP = 'Explain one finding: cropped native/Flutter images, the spec entry with provenance, and the Dart source of the mapped Key.'


def configure(parser):
    parser.add_argument('finding_id', help='a finding id from diff/check output')
    add_target(parser)
    parser.add_argument('--candidate', help='candidate pack root (default: render now)')


def run(args):
    not_implemented('explain', 80)
