"""Component definitions: tools/wpfidelity/components/<component>/."""
from __future__ import annotations

import json
import tomllib
from dataclasses import dataclass
from pathlib import Path

from . import config as config_mod
from . import pack, tolerances
from .errors import ToolError

# probe: references come from an in-app native probe (fixture + FidelityProbe).
# shell: the control lives in the OS shell (for example Start tiles), where no
# probe can run; references are tracked from captured frames.
KINDS = ('probe', 'shell')


@dataclass
class Component:
    id: str
    dir: Path
    meta: dict
    mapping: dict
    cfg: config_mod.Config

    @property
    def packs_dir(self) -> Path:
        return self.cfg.packs_dir / self.id

    @property
    def spec_path(self) -> Path:
        return self.packs_dir / 'spec.json'

    @property
    def kind(self) -> str:
        return self.meta.get('kind', 'probe')

    def native_to_part(self) -> dict[str, str]:
        return {p['native']: name for name, p in self.mapping['parts'].items()}

    def node_ids(self) -> list[str]:
        return [f'{i}.{p}' for i in self.mapping['instances'] for p in self.mapping['parts']]

    def tolerances(self) -> tolerances.Tolerances:
        return tolerances.load(self.dir / 'tolerances.toml', self.cfg.default_tolerances())

    def scenario_dirs(self, only: list[str] | None = None) -> list[Path]:
        found = sorted(p for p in self.packs_dir.glob('*') if (p / 'pack.json').is_file())
        if only:
            missing = set(only) - {p.name for p in found}
            if missing:
                raise ToolError('unknown_scenario', f'No reference pack for scenario(s) {sorted(missing)}.',
                                known=[p.name for p in found])
            found = [p for p in found if p.name in only]
        return found


def load(component_id: str, cfg: config_mod.Config | None = None) -> Component:
    cfg = cfg or config_mod.load()
    directory = cfg.component_dir(component_id)
    meta = tomllib.loads((directory / 'component.toml').read_text(encoding='utf-8'))
    if meta.get('kind', 'probe') not in KINDS:
        raise ToolError('config_invalid', f'{directory / "component.toml"}: kind must be one of {list(KINDS)}',
                        kind=meta.get('kind'))
    mapping = json.loads((directory / 'map.json').read_text(encoding='utf-8'))
    problems = pack.validate_map(mapping)
    if problems:
        raise ToolError('config_invalid', f'{directory / "map.json"} is invalid', problems=[str(p) for p in problems])
    return Component(id=component_id, dir=directory, meta=meta, mapping=mapping, cfg=cfg)


def all_ids(cfg: config_mod.Config | None = None) -> list[str]:
    cfg = cfg or config_mod.load()
    return sorted(p.name for p in cfg.components_dir.glob('*') if (p / 'component.toml').is_file())
