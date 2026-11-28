"""score: deterministic fidelity score per component and for the package."""
from . import add_component, add_target, not_implemented, require_component

HELP = 'Compute the fidelity score (see scoring.toml) per category, component and package.'


def configure(parser):
    add_component(parser, allow_all=True)
    add_target(parser)
    parser.add_argument('--baseline', metavar='GIT_REF', help='report score deltas against GIT_REF')
    parser.add_argument('--write-scoreboard', action='store_true', help='regenerate research/fidelity/SCOREBOARD.md and scoreboard.json')


def run(args):
    require_component(args)
    not_implemented('score', 89)
