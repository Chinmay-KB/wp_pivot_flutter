"""Repository paths and configuration.

Configuration is read from `tools/wpfidelity/wpfidelity.toml` (checked in).
Machine-specific values (paths to Glance, MSBuild, Chrome) may be overridden,
in increasing precedence, by `tools/wpfidelity/wpfidelity.local.toml`
(git-ignored), by `WPFIDELITY_<KEY>` environment variables, and by explicit
command-line flags. `doctor` reports where each machine value came from.
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path
import tomllib

from .errors import ToolError

PACKAGE_DIR = Path(__file__).resolve().parent
TOOL_DIR = PACKAGE_DIR.parent
REPO = TOOL_DIR.parents[1]
CONFIG_FILE = TOOL_DIR / 'wpfidelity.toml'
LOCAL_CONFIG_FILE = TOOL_DIR / 'wpfidelity.local.toml'

MACHINE_KEYS = ('glance_app', 'msbuild', 'flutter', 'chrome', 'segoe_wp_dir', 'sdk_root')


def _read_toml(path: Path) -> dict:
    try:
        return tomllib.loads(path.read_text(encoding='utf-8'))
    except FileNotFoundError:
        return {}
    except tomllib.TOMLDecodeError as exc:
        raise ToolError('config_invalid', f'{path}: {exc}', path=str(path)) from exc


@dataclass
class Config:
    data: dict
    machine: dict = field(default_factory=dict)
    machine_source: dict = field(default_factory=dict)

    @property
    def repo(self) -> Path:
        return REPO

    def path(self, key: str) -> Path:
        value = self.data.get('paths', {}).get(key)
        if not value:
            raise ToolError('config_invalid', f'paths.{key} missing from {CONFIG_FILE.name}')
        return (REPO / value).resolve()

    @property
    def packs_dir(self) -> Path:
        return self.path('packs')

    @property
    def components_dir(self) -> Path:
        return self.path('components')

    def component_dir(self, component: str) -> Path:
        directory = self.components_dir / component
        if not (directory / 'component.toml').is_file():
            known = sorted(p.name for p in self.components_dir.glob('*') if (p / 'component.toml').is_file())
            raise ToolError('unknown_component', f'Unknown component {component!r}.', known=known)
        return directory

    def default_tolerances(self) -> dict:
        return self.data.get('tolerances', {})


def load(overrides: dict | None = None) -> Config:
    data = _read_toml(CONFIG_FILE)
    if not data:
        raise ToolError('config_missing', f'{CONFIG_FILE} not found or empty.')
    local = _read_toml(LOCAL_CONFIG_FILE)
    machine, source = {}, {}
    for key in MACHINE_KEYS:
        value, origin = data.get('machine', {}).get(key, ''), 'wpfidelity.toml'
        if local.get('machine', {}).get(key):
            value, origin = local['machine'][key], 'wpfidelity.local.toml'
        env = os.environ.get('WPFIDELITY_' + key.upper())
        if env:
            value, origin = env, 'env:WPFIDELITY_' + key.upper()
        if overrides and overrides.get(key):
            value, origin = overrides[key], 'argument'
        machine[key] = value
        source[key] = origin if value else 'unset'
    return Config(data=data, machine=machine, machine_source=source)
