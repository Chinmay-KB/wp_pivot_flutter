"""spec: extract expected values from SDK and Toolkit XAML (#75)."""
from __future__ import annotations

from pathlib import Path

from .. import components, config, pack, sources, xamlspec
from ..errors import ToolError

HELP = 'Extract source-derived expected values (spec.json) for a component from SDK and Toolkit XAML.'


def configure(parser):
    parser.add_argument('component')
    parser.add_argument('--out', help='write spec.json here (default: <packs>/<component>/spec.json)')
    parser.add_argument('--no-download', action='store_true', help='fail instead of downloading the pinned Toolkit package')
    parser.add_argument('--sdk-root', help='Windows Phone SDK root (default: machine.sdk_root)')


def build(component: components.Component, sdk_root: str | None, download: bool = True) -> tuple[dict, list[dict]]:
    """Return (spec, notes)."""
    settings = component.meta.get('spec')
    if not settings:
        raise ToolError('config_invalid', f'{component.id}: component.toml has no [spec] section')
    origin = settings.get('source')
    if origin not in ('toolkit', 'sdk'):
        raise ToolError('config_invalid', f'{component.id}: unsupported spec source {origin!r}')
    notes = []
    theme = sources.sdk_theme(sdk_root) if sdk_root else None
    if origin == 'toolkit':
        styles = sources.toolkit_generic(download=download)
    else:
        # SDK controls (Slider, ProgressBar) take their templates from the SDK's own styles.
        styles = sources.sdk_styles(sdk_root) if sdk_root else None
        if styles is None:
            raise ToolError('environment', f'{component.id}: its templates come from the Windows Phone SDK '
                            '(Design/System.Windows.xaml), which was not found. Set machine.sdk_root or pass --sdk-root.')
    resources = xamlspec.Resources.parse(theme.text, theme.id) if theme else None
    if theme is None:
        notes.append({'code': 'sdk_unavailable',
                      'message': 'Windows Phone SDK theme resources not found; StaticResource values are left unresolved.'})
    part_of = component.native_to_part()
    part_of['.'] = part_of.pop('.', 'root')
    result = xamlspec.extract(component.id, styles.text, styles.id, settings['styles'], resources, part_of)
    spec = {
        'schema_version': 1,
        'component': component.id,
        'theme': 'dark',
        'sources': [s.describe() for s in (styles, theme) if s],
        'values': result.values,
        'storyboards': result.storyboards,
        'unresolved': result.unresolved,
    }
    problems = pack.validate_spec(spec)
    if problems:
        raise ToolError('internal_error', 'Extracted spec does not match spec.schema.json', problems=[str(p) for p in problems])
    return spec, notes


def value_of(spec: dict, part: str, prop: str):
    hits = [v for v in spec['values'] if v['part'] == part and v['property'] == prop]
    return hits[0] if hits else None


def storyboard(spec: dict, sb_id: str):
    return next((s for s in spec['storyboards'] if s['id'] == sb_id), None)


def check_expectations(spec: dict, expectations: list[dict]) -> list[dict]:
    out = []
    for e in expectations:
        actual, provenance = None, None
        if 'storyboard' in e:
            sb = storyboard(spec, e['storyboard'])
            provenance = sb and sb['provenance']
            if sb is None:
                actual = 'storyboard not found'
            elif 'duration_ms' in e:
                actual, expected = sb['duration_ms'], e['duration_ms']
            elif 'easing' in e:
                ez = sb['easing']
                actual, expected = (f"{ez['type']}/{ez['mode']}" if ez else 'linear (no GeneratedEasingFunction)'), e['easing']
            elif 'to' in e:
                part, prop = e['target'].split('.')
                target = next((t for t in sb['targets'] if t['part'] == part and t['property'] == prop), None)
                actual, expected = (target or {}).get('to'), e['to']
        else:
            hit = value_of(spec, e['part'], e['property'])
            provenance = hit and hit['provenance']
            actual, expected = (hit['value'] if hit else None), e['value']
        expected = next(e[k] for k in ('value', 'duration_ms', 'easing', 'to') if k in e)
        out.append({'what': e['what'], 'expected': expected, 'actual': actual, 'agrees': actual == expected,
                    'provenance': provenance})
    return out


def run(args):
    cfg = config.load({'sdk_root': args.sdk_root})
    component = components.load(args.component, cfg)
    spec, notes = build(component, cfg.machine.get('sdk_root'), download=not args.no_download)
    out = Path(args.out).resolve() if args.out else component.spec_path
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(pack.dumps(spec), encoding='utf-8', newline='\n')
    expectations = check_expectations(spec, component.meta['spec'].get('expect', []))
    disagreements = [e for e in expectations if not e['agrees']]
    for e in disagreements:
        notes.append({'code': 'documented_value_differs',
                      'message': f"Documented '{e['what']}' but the source gives {e['actual']!r}."})
    return {
        'ok': True,
        'component': component.id,
        'spec_path': str(out),
        'spec_sha256': pack.sha256_file(out),
        'values': len(spec['values']),
        'storyboards': len(spec['storyboards']),
        'unresolved': len(spec['unresolved']),
        'sources': spec['sources'],
        'expectations': expectations,
        'notes': notes,
    }
