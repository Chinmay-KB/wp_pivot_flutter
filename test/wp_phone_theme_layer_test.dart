// The theme layer (#43): the SDK 8.1 light theme, the SDK theme brushes, the
// twenty WP8 accents and WpPhoneThemeData as a Material ThemeExtension.
// Expected colours are copied from the SDK resource files by hand, not read
// back from the implementation, so changing a value fails a test.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

const _dark = WpPhoneThemeData.dark();
const _light = WpPhoneThemeData.light();

WpPhoneThemeData? _captured;

Widget _probe() => Builder(builder: (context) {
      _captured = WpPhoneTheme.of(context);
      return const SizedBox();
    });

void main() {
  group('light theme', () {
    test('SDK 8.1 light PhoneBackground / PhoneForeground', () {
      expect(_light.backgroundColor, const Color(0xffffffff));
      expect(_light.foregroundColor, const Color(0xff000000));
      expect(_light.disabledColor, const Color(0xffdedede));
      expect(_light.accentColor, const Color(0xff3e65ff));
      expect(_light.referenceWidth, 480);
      expect(_light.fontFamily, _dark.fontFamily);
    });

    test('defaults are unchanged and not one of the accents', () {
      expect(const WpPhoneThemeData(), _dark);
      expect(_dark.accentColor, const Color(0xff3e65ff));
      expect(WpAccentColor.values.map((a) => a.color),
          isNot(contains(_dark.accentColor)));
    });

    test('brightness follows the background', () {
      expect(_dark.brightness, Brightness.dark);
      expect(_light.brightness, Brightness.light);
      expect(
          const WpPhoneThemeData(backgroundColor: Color(0xffffffff)).brightness,
          Brightness.light);
    });
  });

  group('SDK brushes', () {
    test('dark dictionary', () {
      expect(_dark.textHighColor, const Color(0xffffffff));
      expect(_dark.textMidColor, const Color(0x99ffffff));
      expect(_dark.textLowColor, const Color(0x73ffffff));
      expect(_dark.baseMediumHighColor, const Color(0xccffffff));
      expect(_dark.baseMediumMidColor, const Color(0x80ffffff));
      expect(_dark.controlDisabledColor, const Color(0x66ffffff));
      expect(_dark.chromeColor, const Color(0xff1f1f1f));
      expect(_dark.baseLowSolidColor, const Color(0xff747474));
      expect(_dark.baseMediumMidSolidColor, const Color(0xff666666));
      expect(_dark.imagePlaceholderColor, const Color(0xff3d3d3d));
      expect(_dark.dimmingColor, const Color(0x99000000));
      expect(_dark.textOverAccentColor, const Color(0xffffffff));
    });

    test('light dictionary', () {
      expect(_light.textHighColor, const Color(0xde000000));
      expect(_light.textMidColor, const Color(0x73000000));
      expect(_light.textLowColor, const Color(0x40000000));
      expect(_light.baseMediumHighColor, const Color(0xbf000000));
      expect(_light.baseMediumMidColor, const Color(0x80000000));
      expect(_light.controlDisabledColor, const Color(0x66000000));
      expect(_light.chromeColor, const Color(0xffdddddd));
      expect(_light.baseLowSolidColor, const Color(0xffbfbfbf));
      expect(_light.baseMediumMidSolidColor, const Color(0xffcccccc));
      expect(_light.imagePlaceholderColor, const Color(0xffcccccc));
      expect(_light.dimmingColor, const Color(0x99ffffff));
      expect(_light.textOverAccentColor, const Color(0xffffffff));
    });
  });

  group('accents', () {
    test('the twenty SDK 8.0 accents in settings order', () {
      expect(WpAccentColor.values.map((a) => a.name).toList(), [
        'lime', 'green', 'emerald', 'teal', 'cyan', //
        'cobalt', 'indigo', 'violet', 'pink', 'magenta', //
        'crimson', 'red', 'orange', 'amber', 'yellow', //
        'brown', 'olive', 'steel', 'mauve', 'taupe',
      ]);
      expect(WpAccentColor.values.map((a) => a.color).toList(), const [
        Color(0xffa4c400), Color(0xff60a917), Color(0xff008a00), //
        Color(0xff00aba9), Color(0xff1ba1e2), Color(0xff0050ef), //
        Color(0xff6a00ff), Color(0xffaa00ff), Color(0xfff472d0), //
        Color(0xffd80073), Color(0xffa20025), Color(0xffe51400), //
        Color(0xfffa6800), Color(0xfff0a30a), Color(0xffe3c800), //
        Color(0xff825a2c), Color(0xff6d8764), Color(0xff647687), //
        Color(0xff76608a), Color(0xff87794e),
      ]);
    });

    test('withAccent swaps only the accent', () {
      final cobalt = _light.withAccent(WpAccentColor.cobalt);
      expect(cobalt.accentColor, const Color(0xff0050ef));
      expect(cobalt.copyWith(accentColor: _light.accentColor), _light);
    });
  });

  group('ThemeExtension', () {
    test('lerp ends and midpoint', () {
      expect(_dark.lerp(_light, 0), _dark);
      expect(_dark.lerp(_light, 1), _light);
      expect(_dark.lerp(null, 0.5), _dark);
      const wide =
          WpPhoneThemeData.light(referenceWidth: 720, fontFamily: 'Other');
      final mid = _dark.lerp(wide, 0.5);
      expect(mid.backgroundColor,
          Color.lerp(const Color(0xff000000), const Color(0xffffffff), 0.5));
      expect(mid.disabledColor,
          Color.lerp(const Color(0xff202020), const Color(0xffdedede), 0.5));
      expect(mid.referenceWidth, 600);
      expect(mid.fontFamily, 'Other');
      expect(_dark.lerp(wide, 0.49).fontFamily, _dark.fontFamily);
    });

    testWidgets('of: widget, then Material extension, then dark',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [_light]),
        home: _probe(),
      ));
      expect(_captured, _light);

      const red = WpPhoneThemeData(accentColor: Color(0xffe51400));
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [_light]),
        home: WpPhoneTheme(data: red, child: _probe()),
      ));
      expect(_captured, red);

      await tester.pumpWidget(MaterialApp(home: _probe()));
      await tester.pumpAndSettle();
      expect(_captured, _dark);
    });

    testWidgets('animates with the MaterialApp theme', (tester) async {
      Widget app(WpPhoneThemeData data) => MaterialApp(
            theme: ThemeData(extensions: [data]),
            home: _probe(),
          );
      await tester.pumpWidget(app(_dark));
      await tester.pumpWidget(app(_light));
      // MaterialApp's theme animation: 200 ms, linear.
      await tester.pump(const Duration(milliseconds: 100));
      expect(_captured!.backgroundColor,
          Color.lerp(const Color(0xff000000), const Color(0xffffffff), 0.5));
      await tester.pumpAndSettle();
      expect(_captured, _light);
    });

    testWidgets('pickers take the light theme from the extension alone',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [_light]),
        home: Material(
          child: WpListPicker<String>(
            header: 'colour',
            items: const ['red', 'green'],
            value: null,
            placeholderText: 'pick one',
            onChanged: (_) {},
          ),
        ),
      ));
      // ComboBoxHeaderForegroundThemeBrush, light: #73000000.
      expect(tester.widget<Text>(find.text('colour')).style!.color,
          const Color(0x73000000));
    });
  });
}
