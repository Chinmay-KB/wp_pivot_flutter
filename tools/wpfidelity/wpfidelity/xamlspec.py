"""Read expected values from control templates (the `spec` command, #75).

Given the Toolkit `Generic.xaml` and the SDK theme resources, emit a
`spec.json` (schema/spec.schema.json): every layout, brush, font and opacity
attribute of every element in the component's templates, and every
visual-state storyboard and generated transition, each with provenance.
"""
from __future__ import annotations

import re
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field

X = '{http://schemas.microsoft.com/winfx/2006/xaml}'
STATIC = re.compile(r'^\{StaticResource\s+([^}\s]+)\s*\}$')
TEMPLATE_BINDING = re.compile(r'^\{TemplateBinding\s+([^}\s]+)\s*\}$')
ACCENT_KEYS = {'PhoneAccentColor'}

# Attribute -> (spec property, unit)
ATTRIBUTES = {
    'Width': ('width', 'px'), 'Height': ('height', 'px'),
    'MinWidth': ('min_width', 'px'), 'MinHeight': ('min_height', 'px'),
    'Margin': ('margin', 'thickness'), 'Padding': ('padding', 'thickness'),
    'BorderThickness': ('border_thickness', 'thickness'),
    'Background': ('background', 'color'), 'Fill': ('fill', 'color'),
    'Foreground': ('foreground', 'color'), 'BorderBrush': ('border_color', 'color'),
    'SwitchForeground': ('switch_foreground', 'color'),
    'FontFamily': ('font_family', 'family'), 'FontSize': ('font_size', 'px'),
    'FontWeight': ('font_weight', 'weight'), 'Opacity': ('opacity', 'opacity'),
    'HorizontalAlignment': ('horizontal_alignment', 'none'), 'VerticalAlignment': ('vertical_alignment', 'none'),
    'CacheMode': ('cache_mode', 'none'),
}
ANIMATED_PROPERTIES = {
    '(TranslateTransform.X)': 'translate_x', '(TranslateTransform.Y)': 'translate_y',
    '(ScaleTransform.ScaleX)': 'scale_x', '(ScaleTransform.ScaleY)': 'scale_y',
    '(RotateTransform.Angle)': 'rotate', 'Opacity': 'opacity', '(UIElement.Opacity)': 'opacity',
}
# Brush properties a single DiscreteObjectKeyFrame can set (resolved as that state's value).
BRUSH_PROPERTIES = {'Fill': 'fill', 'Background': 'background', 'Foreground': 'foreground', 'BorderBrush': 'border_color'}
NAMED_COLORS = {'Transparent': '#00FFFFFF', 'White': '#FFFFFFFF', 'Black': '#FF000000'}
# Dependency-property defaults used when a TemplateBinding source is never set.
UNSET_DEFAULTS = {'Opacity': '1', 'Padding': '0', 'BorderThickness': '0'}
FONT_WEIGHTS = {'Thin': 100, 'ExtraLight': 200, 'Light': 300, 'Normal': 400, 'Medium': 500, 'SemiBold': 600,
                'Bold': 700, 'ExtraBold': 800, 'Black': 900}


def local(tag: str) -> str:
    return tag.split('}', 1)[-1]


def snake(name: str) -> str:
    return re.sub(r'(?<!^)(?=[A-Z])', '_', name).lower()


def parse_duration_ms(text: str) -> float:
    text = text.strip()
    if text in ('0', ''):
        return 0.0
    parts = text.split(':')
    if len(parts) == 1:
        return float(parts[0]) * 86_400_000  # a bare number is days in XAML TimeSpan syntax
    hours, minutes, seconds = (parts + ['0', '0'])[:3] if len(parts) == 3 else ('0', parts[0], parts[1])
    return round((float(hours) * 3600 + float(minutes) * 60 + float(seconds)) * 1000, 6)


def parse_thickness(text: str) -> list[float]:
    values = [float(v) for v in re.split(r'[,\s]+', text.strip()) if v]
    if len(values) == 1:
        return values * 4
    if len(values) == 2:
        return [values[0], values[1], values[0], values[1]]
    return values


def normalize_color(text: str) -> str:
    text = NAMED_COLORS.get(text.strip(), text).strip().upper()
    if not re.fullmatch(r'#[0-9A-F]{6}|#[0-9A-F]{8}', text):
        raise ValueError(f'unsupported colour literal {text}')
    return '#FF' + text[1:] if len(text) == 7 else text


@dataclass
class Resources:
    """Theme resources by key: raw text plus element kind."""
    entries: dict = field(default_factory=dict)
    source_id: str | None = None

    @classmethod
    def parse(cls, text: str, source_id: str) -> 'Resources':
        root = ET.fromstring(text)
        out = cls(source_id=source_id)
        for el in root:
            key = el.get(f'{X}Key')
            if not key:
                continue
            kind = local(el.tag)
            raw = el.get('Color') if kind == 'SolidColorBrush' else (el.text or '').strip()
            out.entries[key] = (kind, raw)
        return out

    def resolve(self, key: str, chain: list[str]):
        """(value, unit) for a StaticResource key, following brush -> colour references."""
        chain.append(key)
        if key in ACCENT_KEYS:
            return 'accent', 'color'
        if key not in self.entries:
            return None, None
        kind, raw = self.entries[key]
        m = STATIC.match(raw or '')
        if m:
            return self.resolve(m.group(1), chain)
        if kind in ('Color', 'SolidColorBrush'):
            return normalize_color(raw), 'color'
        if kind == 'Double':
            return float(raw), 'px'
        if kind == 'FontFamily':
            return raw, 'family'
        if kind == 'Thickness':
            return parse_thickness(raw), 'thickness'
        return raw, 'none'


@dataclass
class Extraction:
    values: list = field(default_factory=list)
    storyboards: list = field(default_factory=list)
    unresolved: list = field(default_factory=list)


class TemplateReader:
    def __init__(self, xaml: str, source_id: str, resources: Resources | None, part_of: dict[str, str]):
        self.root = ET.fromstring(xaml)
        self.source_id = source_id
        self.resources = resources or Resources()
        self.part_of = part_of  # native x:Name -> map part; '.' -> template root part
        self.mapped_parts = set(part_of.values())
        self.out = Extraction()

    def part_for(self, name: str, template_name: str) -> str:
        if name in self.part_of:
            return self.part_of[name]
        part = snake(name)
        if part in self.mapped_parts:  # e.g. a template's own 'Root' must not merge with the instance root
            part = snake(template_name.split(':')[-1]) + '_' + part
        return part

    # -- value resolution ------------------------------------------------------
    def _value(self, raw: str, setters: dict, unit_hint: str, prov: dict):
        m = TEMPLATE_BINDING.match(raw)
        if m:
            prop = m.group(1)
            prov['resolved_from'] = f'TemplateBinding {prop}'
            if prop in setters:
                raw = setters[prop]
            elif prop in UNSET_DEFAULTS:
                raw = UNSET_DEFAULTS[prop]
                prov['resolved_from'] += ' (unset: property default)'
            else:
                return None, unit_hint, f'TemplateBinding {prop} (not set by the style; no brush by default)'
        m = STATIC.match(raw)
        if m:
            chain = []
            value, unit = self.resources.resolve(m.group(1), chain)
            prov['resolved_from'] = ' -> '.join(filter(None, [prov.get('resolved_from'), *chain]))
            if value is None:
                return None, unit_hint, f'StaticResource {m.group(1)} (SDK theme resources unavailable)'
            if unit_hint == 'weight' and isinstance(value, str):
                value = FONT_WEIGHTS.get(value, value)
            return value, unit or unit_hint, None
        if raw.startswith('{'):
            return None, unit_hint, f'unsupported markup {raw}'
        if unit_hint in ('px', 'opacity'):
            try:
                return float(raw), unit_hint, None
            except ValueError:
                return raw, 'none', None
        if unit_hint == 'thickness':
            return parse_thickness(raw), unit_hint, None
        if unit_hint == 'color':
            try:
                return normalize_color(raw), unit_hint, None
            except ValueError:
                return raw, 'none', None
        if unit_hint == 'weight':
            return FONT_WEIGHTS.get(raw, raw), unit_hint, None
        return raw, unit_hint, None

    def _emit(self, part, prop, value, unit, prov, note=None):
        if value is None:
            self.out.unresolved.append({'part': part, 'property': prop, 'reason': note, 'provenance': prov})
            return
        self.out.values.append({'part': part, 'property': prop, 'value': value, 'unit': unit, 'provenance': prov})

    # -- styles ----------------------------------------------------------------
    def style(self, target_type: str) -> ET.Element:
        for el in self.root.iter():
            if local(el.tag) == 'Style' and el.get('TargetType') == target_type:
                return el
        raise KeyError(target_type)

    def setters(self, style: ET.Element) -> tuple[dict, ET.Element | None]:
        values, template = {}, None
        for setter in style:
            if local(setter.tag) != 'Setter':
                continue
            prop = setter.get('Property')
            if setter.get('Value') is not None:
                values[prop] = setter.get('Value')
            for child in setter.iter():
                if local(child.tag) == 'ControlTemplate':
                    template = child
        return values, template

    def read_style(self, target_type: str):
        style = self.style(target_type)
        setters, template = self.setters(style)
        for prop, raw in setters.items():
            if prop in ATTRIBUTES:
                name, unit = ATTRIBUTES[prop]
                prov = {'source': self.source_id, 'template': target_type, 'element': None, 'attribute': f'Setter {prop}'}
                value, unit, note = self._value(raw, {}, unit, prov)
                self._emit('style_' + snake(target_type.split(':')[-1]), name, value, unit, prov, note)
        if template is not None:
            body = [c for c in template if '.' not in local(c.tag)]
            for el in body:
                self._walk(el, target_type, setters, part=self.part_of.get('.', 'root'), prefix='', is_root=True)
            self._states(template, target_type, setters)

    def _walk(self, el, template_name, setters, part, prefix, is_root=False):
        name = el.get(f'{X}Name')
        tag = local(el.tag)
        element_label = name or (prefix.rstrip('.') or None) or ('(root)' if is_root else tag)
        if name:
            part = self.part_for(name, template_name)
            prefix = ''
        for attr, raw in el.attrib.items():
            if attr not in ATTRIBUTES:
                continue
            prop, unit = ATTRIBUTES[attr]
            prov = {'source': self.source_id, 'template': template_name, 'element': element_label, 'attribute': attr}
            value, unit, note = self._value(raw, setters, unit, prov)
            self._emit(part, prefix + prop, value, unit, prov, note)
        counts = {}
        for child in el:
            child_tag = local(child.tag)
            if '.' in child_tag:
                # Property elements: RenderTransform holds named transforms that animations target.
                for transform in child.iter():
                    transform_name = transform.get(f'{X}Name')
                    if transform_name and transform is not child:
                        self.part_of.setdefault(transform_name, part)
                continue
            index = counts.get(child_tag, 0)
            counts[child_tag] = index + 1
            child_prefix = prefix if child.get(f'{X}Name') else f'{prefix}{snake(child_tag)}{index}.'
            self._walk(child, template_name, setters, part, child_prefix)

    # -- visual states -----------------------------------------------------------
    def _easing(self, el: ET.Element | None):
        if el is None:
            return None
        for child in el.iter():
            kind = local(child.tag)
            if kind.endswith('Ease'):
                out = {'type': kind, 'mode': child.get('EasingMode', 'EaseOut')}
                for k, v in child.attrib.items():
                    if k != 'EasingMode':
                        out[k] = float(v)
                return out
        return None

    def _animations(self, storyboard: ET.Element, template_name: str, setters: dict, where: str):
        targets = []
        for anim in storyboard:
            kind = local(anim.tag)
            if not kind.endswith(('Animation', 'AnimationUsingKeyFrames')):
                continue
            target = anim.get('Storyboard.TargetName')
            raw_prop = anim.get('Storyboard.TargetProperty', '')
            part = self.part_for(target or 'unknown', template_name)
            prop = ANIMATED_PROPERTIES.get(raw_prop) or BRUSH_PROPERTIES.get(raw_prop)
            if prop is None and raw_prop.endswith('(SolidColorBrush.Color)'):
                prop = 'background' if 'Background' in raw_prop else ('fill' if 'Fill' in raw_prop else 'color')
            entry = {'part': part, 'property': prop or raw_prop, 'native_target': target, 'native_property': raw_prop,
                     'animation': kind, 'duration_ms': parse_duration_ms(anim.get('Duration', '0'))}
            for attr in ('From', 'To', 'By'):
                if anim.get(attr) is not None:
                    unit = 'color' if 'Color' in kind else 'px'
                    prov = {'source': self.source_id, 'template': template_name, 'element': target, 'attribute': attr}
                    value, _, note = self._value(anim.get(attr), setters, unit, prov)
                    entry[attr.lower()] = value if value is not None else note
            frames = [k for k in anim.iter() if local(k.tag) == 'DiscreteObjectKeyFrame']
            if kind == 'ObjectAnimationUsingKeyFrames' and raw_prop in BRUSH_PROPERTIES and len(frames) == 1:
                prov = {'source': self.source_id, 'template': template_name, 'element': target,
                        'attribute': 'DiscreteObjectKeyFrame.Value'}
                value, _, note = self._value(frames[0].get('Value', ''), setters, 'color', prov)
                entry['to'] = value if value is not None else note
            easing = self._easing(next((c for c in anim if local(c.tag).endswith('.EasingFunction')), None))
            if easing:
                entry['easing'] = easing
            targets.append(entry)
        return targets

    def _states(self, template: ET.Element, template_name: str, setters: dict):
        for group in template.iter():
            if local(group.tag) != 'VisualStateGroup':
                continue
            group_name = group.get(f'{X}Name')
            states = {}
            for state in group.iter():
                if local(state.tag) != 'VisualState':
                    continue
                state_name = state.get(f'{X}Name')
                board = next((c for c in state.iter() if local(c.tag) == 'Storyboard'), None)
                targets = self._animations(board, template_name, setters, state_name) if board is not None else []
                states[state_name] = targets
                self.out.storyboards.append({
                    'id': f'{template_name}/{group_name}/{state_name}', 'kind': 'state', 'group': group_name,
                    'from': None, 'to': state_name,
                    'duration_ms': max([t['duration_ms'] for t in targets], default=0.0), 'begin_ms': 0.0,
                    'easing': None, 'targets': targets,
                    'provenance': {'source': self.source_id, 'template': template_name, 'element': state_name,
                                   'attribute': 'VisualState.Storyboard'}})
            for transition in group.iter():
                if local(transition.tag) != 'VisualTransition':
                    continue
                to, frm = transition.get('To'), transition.get('From')
                easing_el = next((c for c in transition if local(c.tag) == 'VisualTransition.GeneratedEasingFunction'), None)
                easing = self._easing(easing_el)
                targets = [{'part': t['part'], 'property': t['property'], 'to': t.get('to'),
                            'native_target': t['native_target']}
                           for t in states.get(to, []) if 'to' in t]
                self.out.storyboards.append({
                    'id': f'{template_name}/{group_name}/{frm or "*"}->{to or "*"}', 'kind': 'generated_transition',
                    'group': group_name, 'from': frm, 'to': to,
                    'duration_ms': parse_duration_ms(transition.get('GeneratedDuration', '0')), 'begin_ms': 0.0,
                    'easing': easing, 'targets': targets,
                    'note': ('Generated animations interpolate from the current value to each target state value '
                             'using only GeneratedEasingFunction; easing on the state animations is ignored. '
                             'null easing means linear (#69).'),
                    'provenance': {'source': self.source_id, 'template': template_name, 'element': f'{group_name}.Transitions',
                                   'attribute': 'VisualTransition.GeneratedDuration'}})


def extract(component: str, xaml: str, source_id: str, styles: list[str], resources: Resources | None,
            part_of: dict[str, str]) -> Extraction:
    reader = TemplateReader(xaml, source_id, resources, dict(part_of))
    for target_type in styles:
        reader.read_style(target_type)
    return reader.out
