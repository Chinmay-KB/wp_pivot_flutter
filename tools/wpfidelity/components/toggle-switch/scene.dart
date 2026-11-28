// wpfidelity scene for toggle-switch: mirrors tools/native_toggle_switch/MainPage.xaml.
//
// Native page: Grid Margin 12,0,12,0 > StackPanel > title TextBlock (ends at
// y=144) > Wi-Fi (off), Bluetooth (on), Disabled (on, IsEnabled=False). The
// toggles take their natural height so the root bounds are a real check.
// Test-only tooling: reads @visibleForTesting members (keys, painter) on purpose.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../../flutter/probe.dart';

/// Native page title block height (title TextBlock plus its margins, measured
/// by the probe: the first ToggleSwitch starts at y=144).
const double _titleBlock = 144;

class ToggleSwitchScene extends ProbeScene {
  @override
  Widget build(BuildContext context) => const _Page();

  @override
  Map<String, PartAdapter> get adapters => {
        'toggle.track': (e) => _track(e, _Part.track),
        'toggle.gutter': (e) => _track(e, _Part.gutter),
        'toggle.thumb': (e) => _track(e, _Part.thumb),
        'toggle.thumb_center': (e) => _track(e, _Part.thumbCenter),
      };
}

enum _Part { track, gutter, thumb, thumbCenter }

/// Painted geometry, expressed in the native template's terms:
/// SwitchBottom (89x34 accent frame), SwitchBackground (77x20 gutter that
/// slides with the thumb), SwitchThumb (28x38 incl. 4 px side borders) and
/// ThumbCenter (20x38). translate_x is the thumb travel, 0 (off) to 69 (on).
final Map<Element, Element> _trackCache = {};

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
      painter.thumbWhiteLeft - WpToggleSwitchGeometry.thumbOffWhiteLeft;
  final chrome = painter.enabled ? Colors.white : const Color(0xff484848);
  final fill = painter.enabled ? painter.accentColor : const Color(0xff484848);
  switch (part) {
    case _Part.track:
      return {
        'type': 'ToggleTrackPainter.frame',
        'bounds': [
          origin.dx,
          origin.dy + WpToggleSwitchGeometry.frameTop,
          WpToggleSwitchGeometry.trackWidth,
          WpToggleSwitchGeometry.frameHeight
        ],
        'opacity': opacity,
        'background': colorHex(fill),
      };
    case _Part.gutter:
      // Native: 77x20, centred in the 89x34 frame, translated with the thumb.
      return {
        'type': 'ToggleTrackPainter.gutter',
        'bounds': [
          origin.dx + 6 + travel,
          origin.dy + WpToggleSwitchGeometry.frameTop + 7,
          77.0,
          20.0
        ],
        'opacity': opacity,
        'fill': colorHex(Colors.black),
        'transform': {'translate_x': travel},
      };
    case _Part.thumb:
      return {
        'type': 'ToggleTrackPainter.thumb',
        'bounds': [
          origin.dx +
              painter.thumbWhiteLeft -
              WpToggleSwitchGeometry.thumbSideWidth,
          origin.dy,
          WpToggleSwitchGeometry.thumbWhiteWidth +
              2 * WpToggleSwitchGeometry.thumbSideWidth,
          WpToggleSwitchGeometry.trackHeight,
        ],
        'opacity': opacity,
        'border': {
          'color': colorHex(Colors.black),
          'widths': [
            WpToggleSwitchGeometry.thumbSideWidth,
            0.0,
            WpToggleSwitchGeometry.thumbSideWidth,
            0.0
          ]
        },
        'transform': {'translate_x': travel},
      };
    case _Part.thumbCenter:
      return {
        'type': 'ToggleTrackPainter.thumbCenter',
        'bounds': [
          origin.dx + painter.thumbWhiteLeft,
          origin.dy,
          WpToggleSwitchGeometry.thumbWhiteWidth,
          WpToggleSwitchGeometry.trackHeight
        ],
        'opacity': opacity,
        'background': colorHex(chrome),
      };
  }
}

class _Page extends StatefulWidget {
  const _Page();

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
                  child: Text('TOGGLE SWITCH',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                          fontSize: 72,
                          fontWeight: FontWeight.w300,
                          color: Colors.white)),
                ),
              ),
            ),
            WpToggleSwitch(
              key: const ValueKey('wifi'),
              value: wifi,
              header: 'Wi-Fi',
              onChanged: (v) => setState(() => wifi = v),
            ),
            WpToggleSwitch(
              key: const ValueKey('bluetooth'),
              value: bluetooth,
              header: 'Bluetooth',
              onChanged: (v) => setState(() => bluetooth = v),
            ),
            const WpToggleSwitch(
              key: ValueKey('disabled'),
              value: true,
              header: 'Disabled',
              onChanged: null,
            ),
          ],
        ),
      ),
    );
  }
}
