"""validate: check a pack directory against the reference pack schema."""
from pathlib import Path

from .. import pack
from ..errors import ToolError

HELP = 'Validate a reference or candidate pack against the pack schema.'


def configure(parser):
    parser.add_argument('pack', help='path to a pack directory (<component>/<scenario>/)')


def run(args):
    directory = Path(args.pack).resolve()
    if not directory.is_dir():
        raise ToolError('pack_missing', f'No pack directory at {directory}', path=str(directory))
    problems, notes = pack.validate(directory)
    return {'ok': not problems, 'pack': str(directory), 'valid': not problems,
            'problems': [p.to_json() for p in problems], 'notes': notes}
