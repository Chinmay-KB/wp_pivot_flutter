// wpfidelity scene for toggle-switch: mirrors tools/wpfidelity/fixtures/native_toggle_switch/MainPage.xaml.
//
// Native page: Grid Margin 12,0,12,0 > StackPanel > title TextBlock (ends at
// y=144) > Wi-Fi (off), Bluetooth (on), Disabled (on, IsEnabled=False). The
// toggles take their natural height so the root bounds are a real check.
// Test-only tooling: reads @visibleForTesting members (keys, painter) on purpose.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../../flutter/probe_core.dart';

/// Native page title block height (title TextBlock plus its margins, measured
/// by the probe: the first ToggleSwitch starts at y=144).
const double _titleBlock = 144;

class ToggleSwitchScene extends ProbeScene {
  @override
  Widget build(BuildContext context) => _Page(accent: accent);

  @override
  Map<String, PartAdapter> get adapters => {
    'toggle.track': (e) => _track(e, _Part.track),
    'toggle.thumb': (e) => _track(e, _Part.thumb),
    'toggle.thumb_center': (e) => _track(e, _Part.thumbCenter),
  };
}

enum _Part { track, thumb, thumbCenter }

/// Painted geometry in the native template's terms: SwitchBottom (accent
/// frame), SwitchThumb (thumb incl. background-coloured sides) and
/// ThumbCenter. Every rect and colour is read from ToggleTrackPainter's own
/// getters, which paint() draws from, so the probe reports what is drawn.
/// translate_x is the thumb travel from its off position (0 off, 69 on).
final Map<Element, Element> _trackCache = {};

List<double> _global(Offset origin, Rect r) => [
  origin.dx + r.left,
  origin.dy + r.top,
  r.width,
  r.height,
];

Map<String, Object?>? _track(Element instance, _Part part) {
  var element = _trackCache[instance];
  if (element == null || !element.mounted) {
    element = findByKey(instance, WpToggleSwitch.trackKey.value);
    if (element == null) return null;
    _trackCache[instance] = element;
  }
  final paint = element.widget as CustomPaint;
  final painter = paint.painter! as ToggleTrackPainter;
  final box = element.renderObject! as RenderBox;
  final origin = box.localToGlobal(Offset.zero);
  final opacity = effectiveOpacity(box);
  final travel =
      painter.thumbRect.left - WpToggleSwitchGeometry.thumbOffWhiteLeft;
  switch (part) {
    case _Part.track:
      return {
        'type': 'ToggleTrackPainter.frame',
        'bounds': _global(origin, painter.frameRect),
        'opacity': opacity,
        'background': colorHex(painter.fillColor),
      };
    case _Part.thumb:
      final outer = painter.thumbOuterRect;
      final inner = painter.thumbRect;
      return {
        'type': 'ToggleTrackPainter.thumb',
        'bounds': _global(origin, outer),
        'opacity': opacity,
        'border': {
          'color': colorHex(painter.backgroundColor),
          'widths': [
            inner.left - outer.left,
            0.0,
            outer.right - inner.right,
            0.0,
          ],
        },
        'transform': {'translate_x': travel},
      };
    case _Part.thumbCenter:
      return {
        'type': 'ToggleTrackPainter.thumbCenter',
        'bounds': _global(origin, painter.thumbRect),
        'opacity': opacity,
        'background': colorHex(painter.chromeColor),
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
  bool wifi = false;
  bool bluetooth = true;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(
              height: _titleBlock,
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.only(top: 20, left: 12),
                  child: Text(
                    'TOGGLE SWITCH',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: 72,
                      fontWeight: FontWeight.w300,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            WpToggleSwitch(
              key: const ValueKey('wifi'),
              value: wifi,
              header: 'Wi-Fi',
              accentColor: widget.accent,
              onChanged: (v) => setState(() => wifi = v),
            ),
            WpToggleSwitch(
              key: const ValueKey('bluetooth'),
              value: bluetooth,
              header: 'Bluetooth',
              accentColor: widget.accent,
              onChanged: (v) => setState(() => bluetooth = v),
            ),
            WpToggleSwitch(
              key: const ValueKey('disabled'),
              value: true,
              header: 'Disabled',
              accentColor: widget.accent,
              onChanged: null,
            ),
          ],
        ),
      ),
    );
  }
}
