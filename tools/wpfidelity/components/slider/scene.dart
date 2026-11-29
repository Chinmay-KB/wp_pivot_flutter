// wpfidelity scene for slider: mirrors tools/wpfidelity/fixtures/native_slider/MainPage.xaml.
//
// Native page: Grid Margin 12,0,12,0 > StackPanel > title TextBlock, "VALUE"
// label, ValueSlider (0..100, 35), "DISABLED" label, DisabledSlider (0..100,
// 60, IsEnabled=False). The probe measured the sliders' tops at y=163 and
// y=286; the labels and title are page decoration, not under test.
// Test-only tooling: reads @visibleForTesting members (keys, painter) on purpose.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../../flutter/probe_core.dart';

/// Native layout, measured by the probe: the first slider's top, and the gap
/// to the second (12 bottom margin + 26.6 label, rounded).
const double _valueTop = 163;
const double _disabledGap = 39;

/// PhoneTextNormalStyle: 20 px on a 26.6 px line (the native TextBlock
/// height), no letter spacing.
const _label = TextStyle(
  fontSize: 20,
  color: Colors.white,
  height: 1.33,
  leadingDistribution: TextLeadingDistribution.even,
  letterSpacing: 0,
  wordSpacing: 0,
);

class SliderScene extends ProbeScene {
  @override
  Widget build(BuildContext context) => _Page(accent: accent);

  @override
  Map<String, PartAdapter> get adapters => {
    'slider.track': (e) => _part(e, _Part.track),
    'slider.fill': (e) => _part(e, _Part.fill),
    'slider.thumb': (e) => _part(e, _Part.thumb),
  };
}

enum _Part { track, fill, thumb }

/// Painted geometry in the native template's terms: HorizontalTrack,
/// HorizontalFill and HorizontalCenterElement. Every rect and colour comes
/// from WpSliderPainter's own getters, which paint() draws from.
/// translate_x is the thumb's travel from the track's start edge, as the
/// template's TranslateTransform on HorizontalCenterElement.
final Map<Element, Element> _paintCache = {};

List<double> _global(Offset origin, Rect r) => [
  origin.dx + r.left,
  origin.dy + r.top,
  r.width,
  r.height,
];

Map<String, Object?>? _part(Element instance, _Part part) {
  var element = _paintCache[instance];
  if (element == null || !element.mounted) {
    element = findByKey(instance, WpSlider.trackKey.value);
    if (element == null) return null;
    _paintCache[instance] = element;
  }
  final paint = element.widget as CustomPaint;
  final painter = paint.painter! as WpSliderPainter;
  final box = element.renderObject! as RenderBox;
  final origin = box.localToGlobal(Offset.zero);
  final opacity = effectiveOpacity(box);
  final track = painter.trackRect(box.size);
  switch (part) {
    case _Part.track:
      return {
        'type': 'WpSliderPainter.track',
        'bounds': _global(origin, track),
        'opacity': opacity * painter.trackOpacity,
        'fill': colorHex(painter.trackColor),
      };
    case _Part.fill:
      return {
        'type': 'WpSliderPainter.fill',
        'bounds': _global(origin, painter.fillRect(box.size)),
        'opacity': opacity,
        'fill': colorHex(painter.fillColor),
      };
    case _Part.thumb:
      final thumb = painter.thumbRect(box.size);
      return {
        'type': 'WpSliderPainter.thumb',
        'bounds': _global(origin, thumb),
        'opacity': opacity,
        'fill': colorHex(painter.thumbColor),
        'transform': {'translate_x': thumb.left - track.left},
      };
  }
}

class _Page extends StatefulWidget {
  const _Page({this.accent});

  final Color? accent;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  double value = 35;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent ?? const Color(0xff3e65ff);
    return ColoredBox(
      color: Colors.black,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(
              height: _valueTop,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 20,
                    child: Text(
                      'SLIDER',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 72,
                        fontWeight: FontWeight.w300,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 136,
                    child: Text('VALUE', style: _label),
                  ),
                ],
              ),
            ),
            WpSlider(
              key: const ValueKey('value'),
              min: 0,
              max: 100,
              value: value,
              accentColor: accent,
              onChanged: (v) => setState(() => value = v),
            ),
            const SizedBox(
              height: _disabledGap,
              child: Stack(
                children: [
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Text('DISABLED', style: _label),
                  ),
                ],
              ),
            ),
            WpSlider(
              key: const ValueKey('disabled'),
              min: 0,
              max: 100,
              value: 60,
              accentColor: accent,
              onChanged: null,
            ),
          ],
        ),
      ),
    );
  }
}
