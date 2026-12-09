// WpDatePicker / WpTimePicker: the field's SDK geometry, the flyout's
// layout and transition, and choosing values with the wheels.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_date_time_picker.dart';
import 'package:wp_pivot_flutter/src/wp_looping_selector.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _ms = Duration(milliseconds: 1);

Future<void> _pump(WidgetTester tester, Widget child,
    {WpPhoneThemeData theme = const WpPhoneThemeData(),
    bool reducedMotion = false,
    Size size = const Size(480, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: child!,
    ),
    home: WpPhoneTheme(
      data: theme,
      child: Material(
        color: theme.backgroundColor,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 456, child: child),
        ),
      ),
    ),
  ));
}

class _DateHost extends StatefulWidget {
  const _DateHost(this.initial, this.log);
  final DateTime initial;
  final List<DateTime> log;
  @override
  State<_DateHost> createState() => _DateHostState();
}

class _DateHostState extends State<_DateHost> {
  late DateTime value = widget.initial;
  @override
  Widget build(BuildContext context) => WpDatePicker(
        header: 'date',
        value: value,
        firstYear: 2000,
        lastYear: 2050,
        onChanged: (v) => setState(() {
          widget.log.add(v);
          value = v;
        }),
      );
}

class _TimeHost extends StatefulWidget {
  const _TimeHost(this.initial, this.log,
      {super.key, this.twentyFour = false, this.increment = 1});
  final TimeOfDay initial;
  final List<TimeOfDay> log;
  final bool twentyFour;
  final int increment;
  @override
  State<_TimeHost> createState() => _TimeHostState();
}

class _TimeHostState extends State<_TimeHost> {
  late TimeOfDay value = widget.initial;
  @override
  Widget build(BuildContext context) => WpTimePicker(
        header: 'time',
        value: value,
        use24HourFormat: widget.twentyFour,
        minuteIncrement: widget.increment,
        onChanged: (v) => setState(() {
          widget.log.add(v);
          value = v;
        }),
      );
}

Finder _wheel(int i) => find.byKey(WpDatePicker.wheelKey(i));
Finder _wheelItem(int i, int k) => find.descendant(
    of: _wheel(i), matching: find.byKey(WpLoopingSelector.itemKey(k)));

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(WpDatePicker.buttonKey));
  await tester.pump();
  await tester.pump(WpPickerFlyoutMotion.open + _ms);
}

Future<void> _expandWheel(WidgetTester tester, int i) async {
  await tester.tap(_wheelItem(i, 0));
  await tester.pump();
  await tester.pump(WpLoopingSelectorMotion.fade + _ms);
}

/// Expands wheel [i], then taps its item [k] and waits for the snap.
Future<void> _choose(WidgetTester tester, int i, int k) async {
  await _expandWheel(tester, i);
  await tester.tapAt(tester.getCenter(_wheelItem(i, k)));
  await tester.pump();
  await tester.pump(WpLoopingSelectorMotion.select + _ms);
  await tester.pump();
}

Future<void> _command(WidgetTester tester, String label) async {
  // The bar shows its labels only when expanded: tap the icon.
  await tester.tap(find.byIcon(label == 'done' ? Icons.check : Icons.close));
  await tester.pump();
  await tester.pump(WpPickerFlyoutMotion.close + _ms);
}

void main() {
  group('field', () {
    testWidgets('SDK geometry: header, 46.2 border box, 3-pixel border',
        (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []));
      final header = tester.widget<Text>(find.byKey(WpDatePicker.headerKey));
      expect(header.style!.fontSize, closeTo(19.2, 1e-9));
      expect(header.style!.color, const Color(0x99ffffff));
      final headerHeight =
          tester.getSize(find.byKey(WpDatePicker.headerKey)).height;
      final button = tester.getRect(find.byKey(WpDatePicker.buttonKey));
      expect(button.top, closeTo(headerHeight + 7.8, 1e-6));
      expect(button.height, closeTo(46.2, 1e-6));
      expect(button.width, 456);
      final box = tester
          .widget<Container>(find.byKey(WpDatePicker.buttonKey))
          .decoration as BoxDecoration;
      expect((box.border! as Border).top.width, 3);
      expect((box.border! as Border).top.color, const Color(0xffffffff));
      final value = tester.widget<Text>(find.byKey(WpDatePicker.valueKey));
      expect(value.data, '12/9/2026');
      expect(value.style!.fontSize, closeTo(21.768, 1e-9));
      expect(value.style!.fontWeight, FontWeight.w600);
      // The SDK's 7.8 padding is inside the 3-pixel border.
      expect(tester.getTopLeft(find.byKey(WpDatePicker.valueKey)).dx,
          closeTo(3 + 7.8, 1e-6));
      // 11.4 below the border box.
      expect(tester.getSize(find.byType(WpDatePicker)).height,
          closeTo(headerHeight + 7.8 + 46.2 + 11.4, 1e-6));
    });

    testWidgets('pressed: accent fill; disabled: #73FFFFFF, no flyout',
        (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []));
      final g = await tester
          .startGesture(tester.getCenter(find.byKey(WpDatePicker.buttonKey)));
      await tester.pump(const Duration(milliseconds: 200));
      var box = tester
          .widget<Container>(find.byKey(WpDatePicker.buttonKey))
          .decoration as BoxDecoration;
      expect(box.color, const Color(0xff3e65ff));
      await g.cancel();
      await tester.pump();

      await _pump(
          tester, WpDatePicker(value: DateTime(2026, 1, 1), onChanged: null));
      box = tester
          .widget<Container>(find.byKey(WpDatePicker.buttonKey))
          .decoration as BoxDecoration;
      expect((box.border! as Border).top.color, const Color(0x73ffffff));
      await tester.tap(find.byKey(WpDatePicker.buttonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(WpDatePicker.flyoutKey), findsNothing);
    });

    testWidgets('time formats: 12-hour and 24-hour', (tester) async {
      await _pump(tester, _TimeHost(const TimeOfDay(hour: 0, minute: 5), []));
      expect(find.text('12:05 AM'), findsOneWidget);
      await _pump(
          tester,
          _TimeHost(const TimeOfDay(hour: 13, minute: 30), [],
              key: const ValueKey(24), twentyFour: true));
      expect(find.text('13:30'), findsOneWidget);
    });
  });

  group('flyout', () {
    testWidgets('layout: chrome page, title at 44.4, three centred wheels',
        (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []));
      await _open(tester);
      final page = tester.widget<Material>(find.byKey(WpDatePicker.flyoutKey));
      expect(page.color, const Color(0xff1f1f1f));
      final title = find.byKey(WpDatePicker.titleKey);
      expect(tester.widget<Text>(title).data, 'CHOOSE A DATE');
      expect(tester.getTopLeft(title), const Offset(22.8, 44.4));
      expect(tester.widget<Text>(title).style!.fontSize, closeTo(21.768, 1e-9));
      for (var i = 0; i < 3; i++) {
        final r = tester.getRect(_wheel(i));
        expect(r.width, 148);
        expect(r.left, 18 + 148.0 * i);
        // Under the title's 25.8 line and its 21 bottom margin.
        expect(r.top, closeTo(44.4 + 25.8 + 21, 1e-6));
      }
      // Month, day, year (en-US), each collapsed to its accent square.
      expect(find.descendant(of: _wheel(0), matching: find.text('12')),
          findsOneWidget);
      expect(find.descendant(of: _wheel(1), matching: find.text('wednesday')),
          findsOneWidget);
      expect(find.descendant(of: _wheel(2), matching: find.text('2026')),
          findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
    });

    testWidgets('scales with the flyout\'s width', (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []),
          size: const Size(600, 1000));
      await _open(tester);
      const u = 600 / 480;
      expect(tester.getTopLeft(find.byKey(WpDatePicker.titleKey)),
          const Offset(22.8 * u, 44.4 * u));
      expect(tester.getRect(_wheel(0)).width, closeTo(148 * u, 1e-6));
      expect(
          tester.getRect(_wheel(0)).left, closeTo((600 - 444 * u) / 2, 1e-6));
    });

    testWidgets('light theme: #DDDDDD page, #73000000 header, #40000000 off',
        (tester) async {
      const light = WpPhoneThemeData(
          backgroundColor: Color(0xffffffff),
          foregroundColor: Color(0xff000000));
      await _pump(
          tester,
          WpDatePicker(
              header: 'off', value: DateTime(2026, 1, 1), onChanged: null),
          theme: light);
      expect(
          tester.widget<Text>(find.byKey(WpDatePicker.headerKey)).style!.color,
          const Color(0x73000000));
      expect(
          tester.widget<Text>(find.byKey(WpDatePicker.valueKey)).style!.color,
          const Color(0x40000000));
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []), theme: light);
      await _open(tester);
      final page = tester.widget<Material>(find.byKey(WpDatePicker.flyoutKey));
      expect(page.color, const Color(0xffdddddd));
    });

    testWidgets('the route swings the page about its horizontal axis',
        (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []));
      Matrix4 matrix() => tester
          .widget<Transform>(find
              .ancestor(
                  of: find.byKey(WpDatePicker.flyoutKey),
                  matching: find.byType(Transform))
              .first)
          .transform;
      double rad(double d) => d * math.pi / 180;
      await tester.tap(find.byKey(WpDatePicker.buttonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Half way open: -25 degrees (rotateX puts -sin at row 1, column 2).
      expect(matrix().entry(1, 1), closeTo(math.cos(rad(-25)), 1e-3));
      expect(matrix().entry(1, 2), closeTo(-math.sin(rad(-25)), 1e-3));
      await tester.pump(const Duration(milliseconds: 101));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final closing = 90 * (math.e - 1) / (math.exp(2) - 1);
      expect(matrix().entry(1, 2), closeTo(-math.sin(rad(closing)), 1e-3));
    });

    test('transition: RotationX -50 -> 0 linear, -> 90 accelerating', () {
      expect(wpPickerFlyoutRotation(0, false), -50);
      expect(wpPickerFlyoutRotation(0.5, false), -25);
      expect(wpPickerFlyoutRotation(1, false), 0);
      expect(wpPickerFlyoutRotation(1, true), 0);
      // ExponentialEase EaseIn (exponent 2) at 0.5: (e - 1) / (e^2 - 1).
      expect(wpPickerFlyoutRotation(0.5, true), closeTo(90 * 0.268941, 1e-4));
      expect(wpPickerFlyoutRotation(0, true), 90);
      expect(WpPickerFlyoutMotion.open, const Duration(milliseconds: 200));
      expect(WpPickerFlyoutMotion.close, const Duration(milliseconds: 200));
    });

    testWidgets('one wheel expanded at a time', (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []));
      await _open(tester);
      await _expandWheel(tester, 0);
      expect(_wheelItem(0, 1), findsOneWidget);
      await _expandWheel(tester, 1);
      expect(_wheelItem(0, 1), findsNothing);
      expect(_wheelItem(1, 1), findsOneWidget);
    });
  });

  group('choosing', () {
    testWidgets('done commits; the day is clamped to the month',
        (tester) async {
      final log = <DateTime>[];
      await _pump(tester, _DateHost(DateTime(2026, 1, 31, 8, 30), log));
      await _open(tester);
      await _choose(tester, 0, 1); // January -> February
      // The day wheel was rebuilt around 28 February.
      expect(find.descendant(of: _wheel(1), matching: find.text('28')),
          findsOneWidget);
      await _command(tester, 'done');
      expect(log, [DateTime(2026, 2, 28, 8, 30)]);
      expect(find.byKey(WpDatePicker.flyoutKey), findsNothing);
      expect(find.text('2/28/2026'), findsOneWidget);
    });

    testWidgets('cancel and back discard', (tester) async {
      final log = <DateTime>[];
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), log));
      await _open(tester);
      await _choose(tester, 1, 1);
      await _command(tester, 'cancel');
      expect(log, isEmpty);
      await _open(tester);
      await _choose(tester, 1, 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(find.text('12/9/2026'), findsOneWidget);
    });

    testWidgets('years stop at lastYear', (tester) async {
      await _pump(tester, _DateHost(DateTime(2050, 6, 1), []));
      await _open(tester);
      await _expandWheel(tester, 2);
      expect(_wheelItem(2, -1), findsOneWidget);
      expect(_wheelItem(2, 1), findsNothing);
    });

    testWidgets('time: hour, minute, AM/PM; AM/PM does not loop',
        (tester) async {
      final log = <TimeOfDay>[];
      await _pump(
          tester, _TimeHost(const TimeOfDay(hour: 11, minute: 59), log));
      await _open(tester);
      expect(tester.widget<Text>(find.byKey(WpDatePicker.titleKey)).data,
          'CHOOSE A TIME');
      expect(find.descendant(of: _wheel(2), matching: find.text('AM')),
          findsOneWidget);
      // The 12-hour wheel stays in the morning: 11 -> 12 is 0:59.
      await _choose(tester, 0, 1);
      await _choose(tester, 2, 1); // AM -> PM
      expect(_wheelItem(2, 0), findsOneWidget); // AM above
      expect(_wheelItem(2, 2), findsNothing); // nothing after PM
      await _command(tester, 'done');
      expect(log, [const TimeOfDay(hour: 12, minute: 59)]);
      final item = tester.widget<Text>(find.text('12:59 PM'));
      expect(item, isNotNull);
    });

    testWidgets('time: 24-hour has two wheels; minutes step by increment',
        (tester) async {
      final log = <TimeOfDay>[];
      await _pump(
          tester,
          _TimeHost(const TimeOfDay(hour: 23, minute: 50), log,
              twentyFour: true, increment: 15));
      await _open(tester);
      expect(_wheel(2), findsNothing);
      final digits = tester.widget<Text>(
          find.descendant(of: _wheel(0), matching: find.text('23')));
      expect(digits.style!.fontSize, closeTo(51.6, 1e-9));
      // One line box (1.33 x 51.6, less 6 above and below), 6 inside the
      // border on every side: the text block ends 6 + 3 + 6 above the slot.
      final block = find
          .descendant(
              of: find
                  .ancestor(
                      of: find.descendant(
                          of: _wheel(0), matching: find.text('23')),
                      matching: find.byType(Column))
                  .first,
              matching: find.byType(SizedBox))
          .first;
      expect(tester.getSize(block).height, closeTo(51.6 * 1.33 - 12, 1e-6));
      final slot = find.descendant(
          of: _wheel(0), matching: find.byKey(WpLoopingSelector.itemKey(0)));
      expect(tester.getBottomLeft(block).dy,
          closeTo(tester.getBottomLeft(slot).dy - 15, 1e-6));
      expect(tester.getBottomLeft(block).dx - tester.getBottomLeft(slot).dx,
          closeTo(6 + 3 + 6 + 0.96, 1e-6));
      await _choose(tester, 1, 1); // 50 -> 00 (next multiple of 15, looping)
      await _choose(tester, 0, 1); // 23 -> 0
      await _command(tester, 'done');
      expect(log, [const TimeOfDay(hour: 0, minute: 0)]);
    });

    testWidgets('reduced motion: the flyout opens and closes at once',
        (tester) async {
      await _pump(tester, _DateHost(DateTime(2026, 12, 9), []),
          reducedMotion: true);
      await tester.tap(find.byKey(WpDatePicker.buttonKey));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(WpDatePicker.flyoutKey), findsOneWidget);
      final t = tester.widget<Transform>(find
          .ancestor(
              of: find.byKey(WpDatePicker.flyoutKey),
              matching: find.byType(Transform))
          .first);
      expect(t.transform.entry(1, 1), closeTo(1, 1e-9)); // no rotation
    });
  });
}
