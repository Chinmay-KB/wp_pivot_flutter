"""Source extractor (#75) and easing port."""
import json
import math
import unittest
from pathlib import Path

from wpfidelity import components, config, easing, pack, sources, xamlspec
from wpfidelity.commands import spec as spec_cmd
from wpfidelity.errors import ToolError

TOOL = Path(__file__).resolve().parents[1]
EXCERPT = (TOOL / 'tests' / 'data' / 'toolkit_toggleswitch_excerpt.xaml').read_text(encoding='utf-8')
STYLES = ['controls:ToggleSwitch', 'primitives:ToggleSwitchButton']

# A synthetic theme dictionary written for these tests (not SDK content). It
# carries only the keys the excerpt references, with WP8 dark-theme values.
THEME = """<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
  xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" xmlns:System="clr-namespace:System;assembly=mscorlib">
  <Color x:Key="PhoneForegroundColor">#FFFFFFFF</Color>
  <Color x:Key="PhoneBackgroundColor">#FF000000</Color>
  <Color x:Key="PhoneSubtleColor">#99FFFFFF</Color>
  <SolidColorBrush x:Key="PhoneForegroundBrush" Color="{StaticResource PhoneForegroundColor}"/>
  <SolidColorBrush x:Key="PhoneBackgroundBrush" Color="{StaticResource PhoneBackgroundColor}"/>
  <SolidColorBrush x:Key="PhoneSubtleBrush" Color="{StaticResource PhoneSubtleColor}"/>
  <SolidColorBrush x:Key="PhoneAccentBrush" Color="{StaticResource PhoneAccentColor}"/>
  <FontFamily x:Key="PhoneFontFamilyNormal">Segoe WP</FontFamily>
  <FontFamily x:Key="PhoneFontFamilyLight">Segoe WP Light</FontFamily>
  <System:Double x:Key="PhoneFontSizeNormal">20</System:Double>
  <System:Double x:Key="PhoneFontSizeLarge">32</System:Double>
</ResourceDictionary>"""


def toggle_extract(theme=THEME):
    component = components.load('toggle-switch')
    part_of = component.native_to_part()
    resources = xamlspec.Resources.parse(theme, 'test-theme') if theme else None
    return component, xamlspec.extract('toggle-switch', EXCERPT, 'toolkit', STYLES, resources, part_of)


def spec_from(result):
    return {'schema_version': 1, 'component': 'toggle-switch', 'theme': 'dark',
            'sources': [{'id': 'toolkit', 'file': 'excerpt', 'sha256': '0' * 64}],
            'values': result.values, 'storyboards': result.storyboards, 'unresolved': result.unresolved}


class ExtractorTests(unittest.TestCase):
    def setUp(self):
        self.component, self.result = toggle_extract()
        self.spec = spec_from(self.result)

    def value(self, part, prop):
        hit = spec_cmd.value_of(self.spec, part, prop)
        self.assertIsNotNone(hit, f'{part}.{prop} missing')
        return hit

    def test_spec_matches_schema(self):
        self.assertEqual(pack.validate_spec(self.spec), [])

    def test_documented_geometry_with_provenance(self):
        self.assertEqual(self.value('switch_track', 'width')['value'], 89.0)
        self.assertEqual(self.value('track', 'height')['value'], 34.0)
        thumb_w = self.value('thumb', 'width')
        self.assertEqual((thumb_w['value'], self.value('thumb', 'height')['value']), (28.0, 38.0))
        self.assertEqual(thumb_w['provenance'], {'source': 'toolkit', 'template': 'primitives:ToggleSwitchButton',
                                                 'element': 'SwitchThumb', 'attribute': 'Width'})
        self.assertEqual(self.value('root', 'grid0.margin')['value'], [12.0, 5.0, 12.0, 42.0])
        self.assertEqual(self.value('switch_background', 'width')['value'], 77.0)

    def test_brushes_resolve_through_template_binding_and_theme(self):
        track = self.value('track', 'background')
        self.assertEqual(track['value'], 'accent')
        self.assertEqual(track['provenance']['resolved_from'],
                         'TemplateBinding SwitchForeground -> PhoneAccentBrush -> PhoneAccentColor')
        self.assertEqual(self.value('header', 'foreground')['value'], '#99FFFFFF')
        self.assertEqual(self.value('header', 'font_size')['value'], 20.0)
        self.assertEqual(self.value('switch_root', 'background')['value'], '#00FFFFFF')

    def test_checked_transition_is_linear_50ms_to_69(self):
        sb = spec_cmd.storyboard(self.spec, 'primitives:ToggleSwitchButton/CheckStates/*->Checked')
        self.assertEqual(sb['kind'], 'generated_transition')
        self.assertEqual(sb['duration_ms'], 50.0)
        self.assertIsNone(sb['easing'])
        targets = {(t['part'], t['property']): t['to'] for t in sb['targets']}
        self.assertEqual(targets, {('switch_background', 'translate_x'): 69.0, ('thumb', 'translate_x'): 69.0})

    def test_state_storyboard_keeps_its_ignored_easing(self):
        sb = spec_cmd.storyboard(self.spec, 'primitives:ToggleSwitchButton/CheckStates/Checked')
        easings = {t['easing']['type'] for t in sb['targets']}
        self.assertEqual(easings, {'ExponentialEase'})
        self.assertEqual(sb['duration_ms'], 0.0)

    def test_disabled_state_opacity(self):
        sb = spec_cmd.storyboard(self.spec, 'controls:ToggleSwitch/CommonStates/Disabled')
        self.assertEqual({(t['part'], t['property'], t['to']) for t in sb['targets']},
                         {('header', 'opacity', 0.3), ('label', 'opacity', 0.3)})

    def test_expectations_flag_the_easing_discrepancy(self):
        report = spec_cmd.check_expectations(self.spec, self.component.meta['spec']['expect'])
        failing = [e['what'] for e in report if not e['agrees']]
        self.assertEqual(failing, ['check transition exponential ease-out'])

    def test_without_theme_static_resources_are_unresolved_not_guessed(self):
        _, result = toggle_extract(theme=None)
        reasons = {u['reason'] for u in result.unresolved}
        self.assertTrue(any('SDK theme resources unavailable' in r for r in reasons))
        self.assertNotIn(('header', 'font_size'), {(v['part'], v['property']) for v in result.values})

    def test_duration_parsing(self):
        self.assertEqual(xamlspec.parse_duration_ms('0:0:0.05'), 50.0)
        self.assertEqual(xamlspec.parse_duration_ms('00:00:01.5'), 1500.0)
        self.assertEqual(xamlspec.parse_duration_ms('0'), 0.0)


class LiveSourceTests(unittest.TestCase):
    """Full extraction from the pinned Toolkit DLL and the local SDK; skips cleanly when absent."""

    def test_full_toggle_spec_from_dll_and_sdk(self):
        cfg = config.load()
        try:
            sources.toolkit_dll(download=False)
        except Exception:  # noqa: BLE001
            self.skipTest('WPtoolkit not restored locally')
        if not sources.sdk_theme(cfg.machine['sdk_root']):
            self.skipTest('Windows Phone SDK not installed')
        spec, notes = spec_cmd.build(components.load('toggle-switch', cfg), cfg.machine['sdk_root'], download=False)
        self.assertEqual(pack.validate_spec(spec), [])
        self.assertEqual(notes, [])
        checked_in = json.loads((cfg.packs_dir / 'toggle-switch' / 'spec.json').read_text(encoding='utf-8'))
        self.assertEqual(pack.canonical(spec), checked_in, 'research/packs/toggle-switch/spec.json is stale; run wpfidelity spec')

    def test_full_slider_spec_from_sdk_styles(self):
        cfg = config.load()
        if not sources.sdk_styles(cfg.machine['sdk_root']):
            self.skipTest('Windows Phone SDK not installed')
        component = components.load('slider', cfg)
        spec, notes = spec_cmd.build(component, cfg.machine['sdk_root'])
        self.assertEqual(pack.validate_spec(spec), [])
        self.assertEqual((notes, spec['unresolved']), ([], []))
        self.assertTrue(all(e['agrees'] for e in spec_cmd.check_expectations(spec, component.meta['spec']['expect'])))
        checked_in = json.loads((cfg.packs_dir / 'slider' / 'spec.json').read_text(encoding='utf-8'))
        self.assertEqual(pack.canonical(spec), checked_in, 'research/packs/slider/spec.json is stale; run wpfidelity spec')

    def test_sdk_control_without_sdk_is_an_environment_error(self):
        with self.assertRaises(ToolError) as caught:
            spec_cmd.build(components.load('slider'), None)
        self.assertEqual(caught.exception.code, 'environment')


class EasingTests(unittest.TestCase):
    def test_shared_vectors_are_current(self):
        # Compare to 1e-12, not bit for bit: libm sin/exp differ in the last ulp across OSes.
        on_disk = json.loads((TOOL / 'easing_vectors.json').read_text(encoding='utf-8'))
        fresh = easing.vectors()
        self.assertEqual(len(on_disk), len(fresh))
        for a, b in zip(on_disk, fresh):
            self.assertEqual((a['type'], a['mode'], a['params']), (b['type'], b['mode'], b['params']))
            for (ta, va), (tb, vb) in zip(a['points'], b['points']):
                self.assertEqual(ta, tb)
                self.assertAlmostEqual(va, vb, delta=1e-12, msg=f"{a['type']} {a['mode']} t={ta}")

    def test_known_values(self):
        self.assertEqual(easing.ease('CubicEase', 0.25) * 100, 57.8125)  # the #70 seek result
        self.assertAlmostEqual(easing.ease('QuadraticEase', 0.5, 'EaseIn'), 0.25)
        self.assertEqual(easing.ease(None, 0.3), 0.3)

    def test_modes_are_symmetric(self):
        for kind in ('CubicEase', 'SineEase', 'CircleEase', 'ExponentialEase', 'BackEase'):
            for t in (0.1, 0.3, 0.7):
                self.assertAlmostEqual(easing.ease(kind, t, 'EaseOut'), 1 - easing.ease(kind, 1 - t, 'EaseIn'), places=12)
                self.assertAlmostEqual(easing.ease(kind, t, 'EaseInOut') + easing.ease(kind, 1 - t, 'EaseInOut'), 1, places=12)

    def test_endpoints(self):
        for v in easing.vectors():
            first, last = v['points'][0], v['points'][-1]
            self.assertAlmostEqual(first[1], 0.0, places=9, msg=v['type'])
            self.assertAlmostEqual(last[1], 1.0, places=9, msg=v['type'])
            self.assertTrue(all(math.isfinite(p[1]) for p in v['points']))

    def test_from_spec(self):
        f = easing.from_spec({'type': 'ExponentialEase', 'mode': 'EaseOut', 'Exponent': 15.0})
        self.assertAlmostEqual(f(0.5), easing.ease('ExponentialEase', 0.5, 'EaseOut', Exponent=15.0))
        self.assertEqual(easing.from_spec(None)(0.4), 0.4)


if __name__ == '__main__':
    unittest.main()
