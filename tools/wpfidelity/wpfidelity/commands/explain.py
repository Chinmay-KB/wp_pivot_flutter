"""explain: everything needed to act on one finding (#80)."""
from __future__ import annotations

import json
import re
from pathlib import Path

from .. import components, config, pack
from ..diff import Differ
from ..errors import ToolError
from . import add_target
from . import diff as diff_cmd
from . import render as render_cmd

HELP = 'Explain one finding: cropped native/Flutter images, the spec entry with provenance, and the Dart source of the mapped Key.'
CROP_MARGIN = 16
ZOOM = 4
SPEC_PROPERTIES = {'width': ['width'], 'height': ['height'], 'background': ['background', 'switch_foreground'],
                   'fill': ['fill'], 'border_color': ['border_color'], 'border_widths': ['border_thickness'],
                   'foreground': ['foreground'], 'font_size': ['font_size'], 'font_weight': ['font_family', 'font_weight'],
                   'x': ['margin'], 'y': ['margin'], 'baseline': ['margin', 'font_size']}


def configure(parser):
    parser.add_argument('finding_id', help='a finding id from diff/check output (component/scenario/node/property[#kind])')
    add_target(parser)
    parser.add_argument('--candidate', help='candidate root from `render` (default: render now)')


def parse_id(finding_id: str):
    m = re.fullmatch(r'([^/]+)/([^/]+)/([^/]+)/([^#]+)(?:#(.+))?', finding_id)
    if not m:
        raise ToolError('usage', f'Not a finding id: {finding_id!r} (expected component/scenario/node/property[#kind])')
    return m.group(1), m.group(2), m.group(3), m.group(4), m.group(5) or 'value'


def source_location(repo: Path, files: list[Path], needle: str):
    for f in files:
        try:
            lines = f.read_text(encoding='utf-8').splitlines()
        except OSError:
            continue
        for i, line in enumerate(lines, 1):
            if needle in line:
                return {'file': f.relative_to(repo).as_posix(), 'line': i, 'text': line.strip()}
    return None


def dart_location(component, part: str) -> dict:
    repo = component.cfg.repo
    how = component.mapping['parts'][part]['flutter']
    kind, _, name = how.partition(':')
    lib = sorted((repo / 'lib').rglob('*.dart'))
    widget = repo / component.meta.get('widget', '')
    out = {'mapping': how, 'widget_file': component.meta.get('widget')}
    if kind == 'key':
        out['key'] = source_location(repo, lib, f"'{name}'")
        const = re.search(r'static const (\w+)\s*=', out['key']['text']) if out['key'] else None
        if const and out['key']:
            defined_in = repo / out['key']['file']
            usage = source_location(repo, [defined_in], f'.{const.group(1)}')
            if usage:
                lines = defined_in.read_text(encoding='utf-8').splitlines()
                lo, hi = max(0, usage['line'] - 6), min(len(lines), usage['line'] + 6)
                usage['context'] = [f'{i + 1}: {lines[i]}' for i in range(lo, hi)]
                style = next((m.group(1) for line in lines[lo:hi] for m in [re.search(r'style:\s*(\w+)', line)] if m), None)
                if style:
                    definition = source_location(repo, [defined_in], f'final {style} =')
                    if definition:
                        d = definition['line']
                        definition['context'] = [f'{i + 1}: {lines[i]}' for i in range(d - 1, min(len(lines), d + 7))]
                        out['style'] = definition
            out['used_at'] = usage
    elif kind == 'adapter':
        scene = repo / 'tools' / 'wpfidelity' / 'components' / component.id / 'scene.dart'
        out['adapter'] = source_location(repo, [scene], f"'{name}'")
        out['note'] = ('The adapter reads painted geometry from the widget\'s painter getters; change the widget '
                       '(geometry constants, layout or the painter), never the adapter, to fix a finding.')
        # Point at what to change: the widget's geometry constants, with context.
        if widget.is_file():
            lines = widget.read_text(encoding='utf-8').splitlines()
            start = next((i for i, line in enumerate(lines) if re.match(r'class \w*Geometry\b', line)), None)
            if start is not None:
                end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith('}')), len(lines) - 1)
                out['geometry'] = {'file': component.meta.get('widget'), 'line': start + 1,
                                   'context': [f'{i + 1}: {lines[i]}' for i in range(start, end + 1)
                                               if i == start or 'static const' in lines[i]]}
    else:
        out['root'] = source_location(repo, [widget], 'class ') if widget.is_file() else None
    return out


def spec_entries(spec: dict | None, part: str, prop: str, differ: Differ, node: str, end_value=None) -> list:
    if not spec:
        return []
    names = SPEC_PROPERTIES.get(prop, [prop])
    hits = [v for v in spec['values'] if v['part'] == part and (v['property'] in names or v['property'].endswith('.' + names[0]))]
    if prop in ('translate_x', 'translate_y', 'opacity', 'scale_x', 'scale_y', 'rotate') and end_value is not None:
        sb = differ._storyboard_for(node, prop, end_value)
        if sb:
            hits.append({k: sb[k] for k in ('id', 'kind', 'duration_ms', 'easing', 'targets', 'provenance')})
    return hits


def crops(finding, ref: pack.Pack, cand: pack.Pack, out: Path) -> dict:
    """Enlarged native, Flutter and difference crops around the node, from the closest still."""
    from PIL import Image, ImageChops
    from .. import pixels
    stills = pixels.match_stills(ref, cand)
    if not stills:
        return {'native': None, 'flutter': None, 'difference': None}
    t = finding.get('t_ms', -1.0)
    t_still, ref_png, cand_png = min(stills, key=lambda s: ((s[0] < 0) != (t < 0), abs(s[0] - t)))
    boxes = [n['bounds'] for n in (ref.nodes.get(finding['node']), cand.nodes.get(finding['node'])) if n]
    if finding.get('kind') == 'region':
        m = re.search(r'\[(\d+),(\d+),(\d+),(\d+)\]', finding['message'])
        if m:
            l, t0, r, b = map(int, m.groups())
            boxes.append([l, t0, r - l, b - t0])
    if not boxes:
        return {'native': None, 'flutter': None, 'difference': None}
    left = max(0, int(min(b[0] for b in boxes)) - CROP_MARGIN)
    top = max(0, int(min(b[1] for b in boxes)) - CROP_MARGIN)
    right = int(max(b[0] + b[2] for b in boxes)) + CROP_MARGIN
    bottom = int(max(b[1] + b[3] for b in boxes)) + CROP_MARGIN
    a = Image.open(ref_png).convert('RGB')
    b = Image.open(cand_png).convert('RGB').resize(a.size)
    box = (left, top, min(right, a.size[0]), min(bottom, a.size[1]))
    d = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v else 0)
    vis = Image.blend(a, Image.new('RGB', a.size), 0.6)
    vis.paste((255, 40, 40), mask=d)
    out.mkdir(parents=True, exist_ok=True)
    paths = {}
    for name, img in (('native', a), ('flutter', b), ('difference', vis)):
        crop = img.crop(box)
        crop = crop.resize((crop.size[0] * ZOOM, crop.size[1] * ZOOM), Image.NEAREST)
        path = out / f'{name}-crop.png'
        crop.save(path)
        paths[name] = str(path.resolve())
    paths['still_t_ms'] = t_still
    paths['crop_box'] = list(box)
    paths['zoom'] = ZOOM
    return paths


def run(args):
    comp_id, scenario, node, prop, kind = parse_id(args.finding_id)
    cfg = config.load()
    component = components.load(comp_id, cfg)
    if args.candidate:
        candidate_root = Path(args.candidate).resolve()
    else:
        candidate_root = Path(render_cmd.render(component, [scenario], args.target, None)['candidate'])
    differ, _, _, _ = diff_cmd.compare(component, candidate_root, [scenario], args.target, 'auto')
    matches = [f for f in differ.result.findings if f.id == args.finding_id]
    if not matches:
        known = sorted({f.id for f in differ.result.findings})
        raise ToolError('usage', f'No finding {args.finding_id!r} in this diff (it may be fixed or collapsed under another id).',
                        known=known[:50])
    finding = matches[0].to_json()
    part = node.split('.', 1)[1]
    ref, cand = pack.load(component.packs_dir / scenario), pack.load(candidate_root / scenario)
    spec = json.loads(component.spec_path.read_text(encoding='utf-8')) if component.spec_path.is_file() else None
    end_value = None
    if finding['category'] == 'motion':
        rows = [r for r in ref.motion if r['node'] == node and r['property'] == prop]
        end_value = rows[-1]['value'] if rows else None
    notes = []
    try:
        images = crops(finding, ref, cand, candidate_root.parent / 'explain' / re.sub(r'[^A-Za-z0-9_.-]', '_', args.finding_id))
    except ImportError:
        images = {'native': None, 'flutter': None, 'difference': None}
        notes.append({'code': 'pillow_missing', 'message': 'Install Pillow for image crops.'})
    if images['native'] is None:
        notes.append({'code': 'frames_unavailable', 'message': 'No matching stills; images are null.'})
    native_part = component.mapping['parts'][part]['native']
    instance = component.mapping['instances'][node.split('.', 1)[0]]['native']
    return {
        'ok': True,
        'finding': finding,
        'images': images,
        'spec': spec_entries(spec, part, prop, differ, node, end_value),
        'dart': dart_location(component, part),
        'native': {'element': instance if native_part == '.' else native_part, 'instance': instance,
                   'fixture': component.meta['fixture'],
                   'reference': ref.nodes.get(node), 'candidate': cand.nodes.get(node)},
        'notes': notes,
    }
