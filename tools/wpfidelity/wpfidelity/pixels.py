"""Pixel diff of reference and candidate stills (#80).

A confirmation layer for what the structured diff cannot see: anti-aliasing,
clipping, paint order. Only the area inside the mapped instances is compared,
page decoration (the fixture title) is not under test, and text is masked
out of the exact comparison and checked by ink bounding box instead, because
glyph rasterisation differs between engines even with the same font.
"""
from __future__ import annotations

from collections import Counter, deque
from dataclasses import dataclass, field
from pathlib import Path

from .errors import ToolError
from .pack import Pack

TEXT_MASK_PAD = 2       # px around text line bounds excluded from the exact comparison
INK_PAD = 4             # px around text line bounds searched for ink
INK_THRESHOLD = 32      # channel levels above the background that count as ink
REGION_GAP = 2          # px: differing pixels closer than this belong to one region


def _pil():
    try:
        from PIL import Image, ImageChops, ImageDraw, ImageFilter  # noqa: PLC0415
    except ImportError as exc:
        raise ToolError('environment', 'Pillow is required for pixel diff (pip install Pillow).') from exc
    return Image, ImageChops, ImageDraw, ImageFilter


@dataclass
class Region:
    bbox: tuple[int, int, int, int]       # left, top, right (exclusive), bottom (exclusive)
    pixels: int
    expected: str
    actual: str
    node: str | None


@dataclass
class StillResult:
    scenario: str
    t_ms: float
    reference: Path
    candidate: Path
    differing: int
    compared: int
    regions: list = field(default_factory=list)
    ink: list = field(default_factory=list)  # (node, expected bbox, actual bbox)
    missing_ink: list = field(default_factory=list)  # nodes with ink natively but none in the candidate


def _rect(b, pad=0):
    x, y, w, h = b
    return int(x) - pad, int(y) - pad, int(x + w + 0.999) + pad, int(y + h + 0.999) + pad


def compare_area(ref: Pack, cand: Pack, root_part: str | None, instances: list[str]):
    """(area rects, text rects): the union of instance roots, and text line bounds to mask."""
    area, text = [], []
    for p in (ref, cand):
        nodes = p.nodes
        for inst in instances:
            root = nodes.get(f'{inst}.{root_part}')
            if root:
                area.append(_rect(root['bounds']))
        for n in nodes.values():
            if 'text' in n:
                text.append(_rect(n['text'].get('line_bounds') or n['bounds'], TEXT_MASK_PAD))
    return area, text


def _hex(rgb) -> str:
    return '#FF' + ''.join(f'{c:02X}' for c in rgb[:3])


def _components(mask_img, size) -> list[set]:
    """Connected components of nonzero pixels (8-connected) in a mode-L image."""
    w, h = size
    data = mask_img.tobytes()
    seen = bytearray(len(data))
    out = []
    for start, v in enumerate(data):
        if not v or seen[start]:
            continue
        comp, queue = [], deque([start])
        seen[start] = 1
        while queue:
            i = queue.popleft()
            comp.append(i)
            x, y = i % w, i // w
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h:
                        j = ny * w + nx
                        if data[j] and not seen[j]:
                            seen[j] = 1
                            queue.append(j)
        out.append(comp)
    return out


def _nearest_node(bbox, nodes: dict, root_part: str | None = None) -> str | None:
    """The part closest to a region: edge distance (0 when touching or
    overlapping), then the smaller part. Instance roots contain everything, so
    they are chosen only when no other part is within reach."""
    l, t, r, b = bbox
    best, best_score = None, None
    for node_id, n in nodes.items():
        nl, nt, nr, nb = _rect(n['bounds'])
        dx = max(0, nl - r, l - nr)
        dy = max(0, nt - b, t - nb)
        is_root = root_part is not None and node_id.endswith('.' + root_part)
        score = (is_root, dx + dy, (nr - nl) * (nb - nt))
        if best_score is None or score < best_score:
            best, best_score = node_id, score
    return best


def _ink_bbox(img, rect, background):
    crop = img.crop(rect).convert('RGB')
    w, _ = crop.size
    raw = crop.tobytes()
    xs, ys = [], []
    for i in range(0, len(raw), 3):
        if max(abs(raw[i] - background[0]), abs(raw[i + 1] - background[1]), abs(raw[i + 2] - background[2])) > INK_THRESHOLD:
            xs.append((i // 3) % w)
            ys.append((i // 3) // w)
    if not xs:
        return None
    return rect[0] + min(xs), rect[1] + min(ys), rect[0] + max(xs) + 1, rect[1] + max(ys) + 1


def compare_still(scenario, t_ms, ref_png: Path, cand_png: Path, ref: Pack, cand: Pack,
                  root_part, instances, background_hex: str) -> StillResult:
    Image, ImageChops, ImageDraw, ImageFilter = _pil()
    a = Image.open(ref_png).convert('RGB')
    b = Image.open(cand_png).convert('RGB')
    if a.size != b.size:
        b = b.resize(a.size)
    area_rects, text_rects = compare_area(ref, cand, root_part, instances)
    mask = Image.new('L', a.size, 0)
    draw = ImageDraw.Draw(mask)
    for r in area_rects:
        draw.rectangle([r[0], r[1], r[2] - 1, r[3] - 1], fill=255)
    for r in text_rects:
        draw.rectangle([r[0], r[1], r[2] - 1, r[3] - 1], fill=0)
    diff = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v else 0)
    diff = ImageChops.multiply(diff, mask)
    compared = mask.histogram()[255]
    differing = diff.histogram()[255]
    result = StillResult(scenario, t_ms, ref_png, cand_png, differing, compared)
    if differing:
        grown = diff.filter(ImageFilter.MaxFilter(2 * REGION_GAP + 1)) if REGION_GAP else diff
        w = a.size[0]
        raw = diff.tobytes()
        pa, pb = a.load(), b.load()
        for comp in _components(grown, a.size):
            pts = [i for i in comp if raw[i]]
            if not pts:
                continue
            xs, ys = [i % w for i in pts], [i // w for i in pts]
            bbox = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
            exp = Counter(pa[i % w, i // w] for i in pts).most_common(1)[0][0]
            act = Counter(pb[i % w, i // w] for i in pts).most_common(1)[0][0]
            result.regions.append(Region(bbox, len(pts), _hex(exp), _hex(act), _nearest_node(bbox, ref.nodes, root_part)))
        result.regions.sort(key=lambda r: -r.pixels)
    bg = tuple(int(background_hex[i:i + 2], 16) for i in (3, 5, 7))
    for node_id, n in ref.nodes.items():
        c = cand.nodes.get(node_id)
        if 'text' not in n or not c or 'text' not in c:
            continue
        ea = _ink_bbox(a, _rect(n['text'].get('line_bounds') or n['bounds'], INK_PAD), bg)
        eb = _ink_bbox(b, _rect(c['text'].get('line_bounds') or c['bounds'], INK_PAD), bg)
        if ea and eb:
            result.ink.append((node_id, ea, eb))
        elif ea and not eb:
            result.missing_ink.append(node_id)
    return result


def match_stills(ref: Pack, cand: Pack) -> list[tuple[float, Path, Path]]:
    """Pair reference and candidate stills by time (all negative times are 'rest before input')."""
    if not ref.frames or not cand.frames:
        return []
    out = []
    for rf in ref.frames['frames']:
        options = [cf for cf in cand.frames['frames'] if (cf['t_ms'] < 0) == (rf['t_ms'] < 0)]
        if not options:
            continue
        cf = min(options, key=lambda f: abs(f['t_ms'] - rf['t_ms']))
        if rf['t_ms'] >= 0 and abs(cf['t_ms'] - rf['t_ms']) > 1.0:
            continue
        out.append((rf['t_ms'], ref.path / rf['file'], cand.path / cf['file']))
    return out


def unmatched_stills(ref: Pack, cand: Pack) -> list[float]:
    """Reference still times with no candidate still (never silently skipped, #79)."""
    if not ref.frames or not ref.frames['frames']:
        return []
    matched = {t for t, _, _ in match_stills(ref, cand)}
    return [f['t_ms'] for f in ref.frames['frames'] if f['t_ms'] not in matched]


def contact_sheet(results: list[StillResult], out: Path, crop_to: tuple | None = None) -> Path:
    """native | flutter | difference for each still, labelled with scenario and t_ms."""
    Image, ImageChops, ImageDraw, _ = _pil()
    rows = []
    for r in results:
        a = Image.open(r.reference).convert('RGB')
        b = Image.open(r.candidate).convert('RGB').resize(a.size)
        d = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v else 0)
        vis = Image.blend(a, Image.new('RGB', a.size, (0, 0, 0)), 0.6)
        vis.paste((255, 40, 40), mask=d)
        draw = ImageDraw.Draw(vis)
        for reg in r.regions[:12]:
            draw.rectangle([reg.bbox[0] - 1, reg.bbox[1] - 1, reg.bbox[2], reg.bbox[3]], outline=(255, 220, 0))
        panels = [a, b, vis]
        if crop_to:
            panels = [p.crop(crop_to) for p in panels]
        w, h = panels[0].size
        row = Image.new('RGB', (w * 3 + 8, h + 22), (40, 40, 40))
        for i, p in enumerate(panels):
            row.paste(p, (i * (w + 4), 22))
        ImageDraw.Draw(row).text((4, 4), f'{r.scenario}  t={r.t_ms:g} ms   native | flutter | difference '
                                         f'({r.differing} px outside text)', fill=(230, 230, 230))
        rows.append(row)
    if not rows:
        raise ToolError('internal_error', 'no stills to put on a contact sheet')
    sheet = Image.new('RGB', (max(r.size[0] for r in rows), sum(r.size[1] for r in rows)), (20, 20, 20))
    y = 0
    for row in rows:
        sheet.paste(row, (0, y))
        y += row.size[1]
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    return out
