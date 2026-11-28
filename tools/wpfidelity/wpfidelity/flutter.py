"""Drive the Flutter probe (tools/wpfidelity/flutter/render_test.dart)."""
from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from .components import Component
from .errors import ToolError

ENTRY = 'tools/wpfidelity/flutter/render_test.dart'


def executable(configured: str) -> str:
    path = shutil.which(configured or 'flutter')
    if not path:
        raise ToolError('environment', f'Flutter not found ({configured!r}); install it or set machine.flutter.')
    return path


def version(flutter: str) -> str:
    """Framework version from the SDK's cache file (fast; `flutter --version` takes seconds)."""
    root = Path(flutter).resolve().parent.parent
    for candidate in (root / 'bin' / 'cache' / 'flutter.version.json',):
        try:
            return json.loads(candidate.read_text(encoding='utf-8'))['frameworkVersion']
        except (OSError, KeyError, json.JSONDecodeError):
            pass
    try:
        return (root / 'version').read_text(encoding='utf-8').strip()
    except OSError:
        return 'unknown'


def run_probe(component: Component, scenarios: list[tuple[str, Path]], raw_root: Path, *,
              flutter: str, segoe_dir: str | None, grid_ms: float = 1.0, timeout_s: int = 600,
              project: Path | None = None, extra_still_times: dict | None = None) -> dict:
    """Render every (scenario, reference_dir) into raw_root/<scenario>. Returns {scenario: raw_dir}."""
    request = {
        'component': component.id,
        'map': component.mapping,
        'segoe_wp_dir': segoe_dir or '',
        'sample_grid_ms': grid_ms,
        'scenarios': [{'scenario': s, 'reference': str(ref), 'out': str(raw_root / s),
                       'extra_still_times': (extra_still_times or {}).get(s, [])} for s, ref in scenarios],
    }
    repo = project or component.cfg.repo  # `check --baseline` renders another checkout's lib/
    if not (repo / '.dart_tool' / 'package_config.json').is_file():
        # Fresh checkout: resolve packages once; later runs use --no-pub for speed.
        got = subprocess.run([flutter, 'pub', 'get'], cwd=repo, capture_output=True, text=True, encoding='utf-8',
                             errors='replace', timeout=timeout_s)
        if got.returncode:
            raise ToolError('environment', 'flutter pub get failed', stderr_tail=(got.stdout + got.stderr).splitlines()[-20:])
    with tempfile.NamedTemporaryFile('w', suffix='.json', delete=False, encoding='utf-8') as f:
        json.dump(request, f)
        request_path = f.name
    try:
        result = subprocess.run([flutter, 'test', '--no-pub', ENTRY, f'--dart-define=WPF_REQUEST={request_path}'],
                                cwd=repo, capture_output=True, text=True, encoding='utf-8',
                                errors='replace', timeout=timeout_s)
    except subprocess.TimeoutExpired as exc:
        raise ToolError('timeout', f'flutter test did not finish within {timeout_s}s') from exc
    finally:
        Path(request_path).unlink(missing_ok=True)
    if result.returncode:
        tail = [line for line in (result.stdout + result.stderr).splitlines() if line.strip()][-40:]
        raise ToolError('render_failed', 'The Flutter probe failed; see stderr_tail.', stderr_tail=tail)
    return {s: raw_root / s for s, _ in scenarios}
