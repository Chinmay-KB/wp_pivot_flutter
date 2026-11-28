"""capture: build, deploy and run a native fixture, export a reference pack. Needs the emulator."""
from . import add_component, add_scenario, not_implemented

HELP = 'Capture reference packs from the native fixture on the emulator (Windows + WP SDK + Glance only).'
REPORTS_ELAPSED = True


def configure(parser):
    add_component(parser)
    add_scenario(parser)
    parser.add_argument('--glance-app', help='path to the Glance app checkout (contains wpmirror/)')
    parser.add_argument('--out', help='pack root to write into (default: the configured packs directory)')
    parser.add_argument('--repeat', type=int, default=1, help='capture each scenario N times and check reproducibility')


def run(args):
    not_implemented('capture', 76)
