"""doctor: report what this machine can run."""
from . import not_implemented

HELP = 'Report toolchain, emulator and pack availability, and which commands will work here.'


def configure(parser):
    parser.add_argument('--glance-app', help='path to the Glance app checkout (contains wpmirror/)')


def run(args):
    not_implemented('doctor', 81)
