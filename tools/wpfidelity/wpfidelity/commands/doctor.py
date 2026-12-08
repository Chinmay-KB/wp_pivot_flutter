"""doctor: report what this machine can run (#81)."""
from __future__ import annotations

import importlib.util
import os
import platform
import shutil
import sys
from pathlib import Path

from .. import components, config, emulator, flutter, sources
from ..errors import ToolError
from . import list_cmd

HELP = 'Report toolchain, emulator and pack availability, and which commands will work here.'
SEGOE_FACES = ('SegoeWP-Light.ttf', 'SegoeWP-Semilight.ttf', 'SegoeWP.ttf', 'SegoeWP-Semibold.ttf', 'SegoeWP-Bold.ttf',
               'SegoeWP-Black.ttf')


def configure(parser):
    parser.add_argument('--glance-app', help='path to the Glance app checkout (contains wpmirror/)')
    parser.add_argument('--install-chrome', action='store_true',
                        help=f'download the pinned Chrome for Testing used by --target chrome')
    parser.add_argument('--probe-emulator', action='store_true',
                        help='also attach to the emulator briefly to confirm it is ready (needs the bridge to be free)')


def run(args):
    cfg = config.load({'glance_app': args.glance_app})
    checks = []

    def check(name, ok, detail, source=None):
        entry = {'name': name, 'ok': None if ok is None else bool(ok), 'detail': detail}  # None: not determined
        if source:
            entry['source'] = source
        checks.append(entry)
        return bool(ok)

    m = cfg.machine
    src = cfg.machine_source
    check('python', sys.version_info >= (3, 11), platform.python_version())
    pkg = Path(__file__).resolve().parents[1]
    installed = importlib.util.find_spec('wpfidelity')
    check('install', True, f'wpfidelity from {pkg} ({"editable/PYTHONPATH" if installed else "path"})')
    has_pillow = check('pillow', importlib.util.find_spec('PIL') is not None,
                       'Pillow present (pixel diff, contact sheets, explain crops)' if importlib.util.find_spec('PIL')
                       else 'missing: pip install Pillow')
    try:
        exe = flutter.executable(m.get('flutter'))
        has_flutter = check('flutter', True, f'Flutter {flutter.version(exe)} at {exe}', src.get('flutter'))
    except ToolError as exc:
        has_flutter = check('flutter', False, exc.message, src.get('flutter'))
    seg_dir = Path(m.get('segoe_wp_dir') or '')
    faces = [f for f in SEGOE_FACES if (seg_dir / f).is_file()] if m.get('segoe_wp_dir') else []
    has_segoe = check('segoe_wp', len(faces) == len(SEGOE_FACES),
                      f'{len(faces)}/{len(SEGOE_FACES)} Segoe WP faces in {seg_dir}' if m.get('segoe_wp_dir')
                      else 'machine.segoe_wp_dir unset: text renders with the Selawik fallback (text findings unverified)',
                      src.get('segoe_wp_dir'))
    has_sdk = check('wp_sdk', bool(m.get('sdk_root')) and sources.sdk_theme(m['sdk_root']) is not None,
                    f'Windows Phone SDK 8.0 theme resources under {m.get("sdk_root")}', src.get('sdk_root'))
    has_msbuild = check('msbuild', bool(m.get('msbuild')) and Path(m['msbuild']).is_file(), str(m.get('msbuild')),
                        src.get('msbuild'))
    iset = Path(m.get('sdk_root') or '') / 'v8.1' / 'Tools' / 'IsolatedStorageExplorerTool' / 'ISETool.exe'
    has_iset = check('isetool', iset.is_file(), str(iset))
    glance = Path(m.get('glance_app') or '')
    has_glance = check('glance', bool(m.get('glance_app')) and (glance / 'wpmirror' / 'emulator.py').is_file(),
                       str(glance) if m.get('glance_app') else
                       'machine.glance_app unset (wpfidelity.local.toml, WPFIDELITY_GLANCE_APP or --glance-app)',
                       src.get('glance_app'))
    bridges = emulator.bridge_processes() if os.name == 'nt' else []
    bridge_free = check('bridge_free', not bridges, 'no other emulator bridge attached' if not bridges
                        else f'bridge processes attached: {bridges}')
    emulator_ok = None
    if args.probe_emulator and has_glance and bridge_free:
        try:
            g = emulator.Glance(glance)
            status = g.open()
            g.close()
            emulator_ok = check('emulator', True, f"{status.get('vm')} ready")
        except ToolError as exc:
            emulator_ok = check('emulator', False, exc.message)
    else:
        check('emulator', None, 'not probed (pass --probe-emulator)' if has_glance else 'needs Glance')
    try:
        toolkit = sources.toolkit_dll(download=False)
        check('toolkit', True, f'WPtoolkit {sources.TOOLKIT_VERSION} at {toolkit}')
    except ToolError:
        check('toolkit', None, f'WPtoolkit {sources.TOOLKIT_VERSION} not restored yet; `spec` downloads it once')
    from .. import chrome
    if args.install_chrome:
        chrome.install()
    exe = chrome.executable()
    has_chrome = check('chrome', exe is not None,
                       f'Chrome for Testing {chrome.VERSION} at {exe}' if exe else
                       f'Chrome for Testing {chrome.VERSION} not installed: run `python -m wpfidelity doctor --install-chrome`'
                       ' (or let the first --target chrome render download it)')

    capture_ok = os.name == 'nt' and has_glance and has_msbuild and has_iset and bridge_free and emulator_ok is not False
    commands = {
        'list': {'available': True},
        'validate': {'available': True},
        'spec': {'available': True, **({} if has_sdk else {'note': 'without the SDK, theme values stay unresolved'})},
        'render': {'available': has_flutter, **({} if has_flutter else {'reason': 'Flutter not found'}),
                   'targets': {'tester': has_flutter, 'chrome': has_flutter and has_chrome}},
        'diff': {'available': has_flutter, **({} if has_pillow else {'note': 'no pixel diff without Pillow'})},
        'check': {'available': has_flutter},
        'explain': {'available': has_flutter},
        'capture': {'available': bool(capture_ok),
                    **({} if capture_ok else {'reason': 'needs Windows, MSBuild, ISETool, Glance, a running emulator and a free bridge'})},
        'track': {'available': has_pillow, **({} if has_pillow else {'reason': 'Pillow not installed'})},
    }
    packs = []
    for cid in components.all_ids(cfg):
        info = list_cmd.describe(components.load(cid, cfg))
        for s in info['scenarios']:
            packs.append({'component': cid, 'scenario': s['id'], 'status': s['pack'], 'frames': s['frames']})
    notes = []
    if not has_segoe:
        notes.append({'code': 'font_fallback', 'message': 'Segoe WP not found: typography cannot be verified on this machine.'})
    return {'ok': True, 'checks': checks, 'commands': commands, 'packs': packs, 'notes': notes,
            'platform': {'os': platform.platform(), 'python': sys.executable}}
