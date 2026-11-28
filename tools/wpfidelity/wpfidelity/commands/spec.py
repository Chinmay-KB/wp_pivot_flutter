"""spec: extract expected values from SDK and Toolkit XAML."""
from . import not_implemented

HELP = 'Extract source-derived expected values (spec.json) for a component from SDK and Toolkit XAML.'


def configure(parser):
    parser.add_argument('component')
    parser.add_argument('--out', help='also write spec.json to this path')


def run(args):
    not_implemented('spec', 75)
