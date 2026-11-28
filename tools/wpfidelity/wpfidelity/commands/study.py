"""study: list, run and test the evidence-study tools under tools/wpfidelity/studies.

The studies are the capture and analysis pipelines behind the published
Pivot, Start-screen and component research, written before the testbench.
They keep their own command lines (see each study's README); this command
makes them reachable through the one CLI. New fidelity work uses capture,
check and the other testbench commands instead.
"""
from __future__ import annotations

import argparse
import ast
import os
import subprocess
import sys

from .. import config
from ..errors import ToolError

HELP = 'List, run or test the evidence-study tools (tools/wpfidelity/studies) behind the published research.'
TAIL = 40


def configure(parser):
    parser.add_argument('--python', metavar='EXE',
                        help='interpreter for the study (default: this one). Studies need numpy, Pillow, matplotlib and '
                             'imageio-ffmpeg (studies/components/requirements.txt), plus scipy for capture; '
                             'emulator capture scripts run under the Glance venv.')
    parser.add_argument('action', choices=('list', 'run', 'test'))
    parser.add_argument('study', nargs='?', help='study name, for example launcher')
    parser.add_argument('script', nargs='?', help='script to run, for example analyze.py (run only)')
    parser.add_argument('args', nargs=argparse.REMAINDER, help='arguments passed to the script (after --)')


def _root(cfg):
    return cfg.repo / 'tools' / 'wpfidelity' / 'studies'


def _summary(path) -> str:
    try:
        doc = ast.get_docstring(ast.parse(path.read_text(encoding='utf-8'))) or ''
    except (SyntaxError, UnicodeDecodeError):
        doc = ''
    return doc.strip().splitlines()[0] if doc.strip() else ''


def _study(cfg, name):
    root = _root(cfg)
    known = sorted(p.name for p in root.iterdir() if p.is_dir() and not p.name.startswith(('.', '__')))
    if name not in known:
        raise ToolError('usage', f'Unknown study {name!r}.', known=known)
    return root / name


def _tail(text: str) -> list[str]:
    return [line for line in text.splitlines() if line.strip()][-TAIL:]


def run(args):
    cfg = config.load()
    root = _root(cfg)
    if args.action == 'list':
        studies = []
        for d in sorted(p for p in root.iterdir() if p.is_dir() and not p.name.startswith(('.', '__'))):
            scripts = [{'script': f.name, 'summary': _summary(f)} for f in sorted(d.glob('*.py')) if not f.name.startswith('test_')]
            studies.append({'study': d.name, 'path': d.relative_to(cfg.repo).as_posix(),
                            'readme': (d / 'README.md').relative_to(cfg.repo).as_posix() if (d / 'README.md').is_file() else None,
                            'scripts': scripts, 'dart': sorted(f.name for f in d.glob('*.dart')),
                            'tests': sorted(f.name for f in d.glob('test_*.py'))})
        fixtures = sorted(p.relative_to(cfg.repo).as_posix() for p in (root.parent / 'fixtures').iterdir() if p.is_dir())
        return {'ok': True, 'studies': studies, 'fixtures': fixtures}
    if not args.study:
        raise ToolError('usage', f'study {args.action} needs a study name')
    directory = _study(cfg, args.study)
    python = args.python or sys.executable
    if args.action == 'test':
        argv = [python, '-m', 'unittest', 'discover', '-s', str(directory), '-p', 'test_*.py']
    else:
        if not args.script:
            raise ToolError('usage', 'study run needs a script, for example: study run launcher analyze.py -- --help')
        script = directory / args.script
        if not script.is_file() or script.suffix != '.py':
            raise ToolError('usage', f'No script {args.script!r} in {directory.name}',
                            known=sorted(f.name for f in directory.glob('*.py') if not f.name.startswith('test_')))
        passthrough = args.args[1:] if args.args[:1] == ['--'] else args.args
        argv = [python, str(script), *passthrough]
    # Some studies import siblings as tools.wpfidelity.studies.<study>.<module>.
    env = dict(os.environ, PYTHONPATH=os.pathsep.join(filter(None, [str(cfg.repo), os.environ.get('PYTHONPATH')])))
    result = subprocess.run(argv, cwd=cfg.repo, env=env, capture_output=True, text=True, encoding='utf-8', errors='replace')
    fields = {'study': args.study, 'argv': argv[1:], 'exit_code': result.returncode,
              'stdout_tail': _tail(result.stdout), 'stderr_tail': _tail(result.stderr)}
    if result.returncode:
        raise ToolError('study_failed', f'{" ".join(argv[1:3])} exited with {result.returncode}', **fields)
    return {'ok': True, **fields}
