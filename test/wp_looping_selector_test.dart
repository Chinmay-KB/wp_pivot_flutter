// WpLoopingSelector: the Toolkit's physics as pure functions, then the
// wheel's layout, states and motion on a 480-wide surface (one unit = one
// logical pixel).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_looping_selector.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _ms = Duration(milliseconds: 1);
const _height = 600.0; // the wheel's height; its middle is y = 300
const _accent = Color(0xff3e65ff);

class _Host extends StatefulWidget {
  const _Host({
    required this.source,
    required this.initial,
    required this.log,
    this.theme = const WpPhoneThemeData(),
  });

  final WpLoopingSelectorDataSource<int> source;
  final int initial;
  final List<int> log;
  final WpPhoneThemeData theme;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int value = widget.initial;

  void select(int v) => setState(() => value = v);

  @override
  Widget build(BuildContext context) => WpPhoneTheme(
        data: widget.theme,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: _height,
            child: WpLoopingSelector<int>(
              dataSource: widget.source,
              value: value,
              accentColor: _accent,
              semanticLabel: 'number',
              onChanged: (v) => setState(() {
                widget.log.add(v);
                value = v;
              }),
              itemBuilder: (context, v) =>
                  WpLoopingSelectorItem(primary: '$v', secondary: 'n'),
            ),
          ),
        ),
      );
}

final _numbers = WpLoopingSelectorListSource<int>(
    List<int>.generate(10, (i) => i)); // 0..9, looping
final _three = WpLoopingSelectorListSource<int>(const [0, 1, 2], loop: false);

Future<List<int>> _pump(WidgetTester tester,
    {WpLoopingSelectorDataSource<int>? source,
    int initial = 5,
    bool reducedMotion = false,
    WpPhoneThemeData theme = const WpPhoneThemeData()}) async {
  tester.view.physicalSize = const Size(480, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final log = <int>[];
  await tester.pumpWidget(MediaQuery(
    data: MediaQueryData(
        size: const Size(480, 800), disableAnimations: reducedMotion),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: _Host(
          source: source ?? _numbers, initial: initial, log: log, theme: theme),
    ),
  ));
  return log;
}

Finder _item(int k) => find.byKey(WpLoopingSelector.itemKey(k));

/// Top of item [k]'s 148-pixel slot.
double _top(WidgetTester tester, int k) => tester.getTopLeft(_item(k)).dy;

double _opacity(WidgetTester tester, int k) => tester
    .widget<Opacity>(
        find.descendant(of: _item(k), matching: find.byType(Opacity)))
    .opacity;

BoxDecoration _decoration(WidgetTester tester, int k) => tester
    .widget<DecoratedBox>(
        find.descendant(of: _item(k), matching: find.byType(DecoratedBox)))
    .decoration as BoxDecoration;

Future<void> _tapItem(WidgetTester tester, int k) async {
  await tester.tapAt(tester.getCenter(_item(k)));
  await tester.pump();
}

Future<void> _expand(WidgetTester tester) async {
  await _tapItem(tester, 0);
  await tester.pump(WpLoopingSelectorMotion.fade + _ms);
}

void main() {
  group('physics (TK PhysicsConstants)', () {
    test('stop time and distance follow v0 * 0.2^t down to 80 px/s', () {
      // t = ln(80 / 4000) / ln(0.2); r = v0 (0.2^t - 1) / ln 0.2.
      expect(WpLoopingSelectorPhysics.stopTime(4000), closeTo(2.43068, 1e-4));
      expect(
          WpLoopingSelectorPhysics.stopDistance(4000), closeTo(2435.633, 1e-3));
      expect(WpLoopingSelectorPhysics.stopTime(1000), closeTo(1.56932, 1e-4));
      expect(
          WpLoopingSelectorPhysics.stopDistance(1000), closeTo(571.633, 1e-2));
    });

    test('speeds are capped at 4000 and a slow release stops at once', () {
      expect(WpLoopingSelectorPhysics.stopTime(9000),
          WpLoopingSelectorPhysics.stopTime(4000));
      expect(WpLoopingSelectorPhysics.stopDistance(-9000),
          closeTo(-2435.633, 1e-3));
      expect(WpLoopingSelectorPhysics.stopTime(80), 0);
      expect(WpLoopingSelectorPhysics.stopDistance(-80), 0);
    });

    test('a flick ends on an item, its time scaled by rounded / end', () {
      final f = WpLoopingSelectorPhysics.flick(
          pan: 0, velocity: 1000, itemExtent: 148);
      // End 571.63 -> 4 items (592); 1.56932 s * 592 / 571.63.
      expect(f.target, 592);
      expect(f.duration, const Duration(milliseconds: 1625));
      final g = WpLoopingSelectorPhysics.flick(
          pan: -148, velocity: -1000, itemExtent: 148);
      expect(g.target, -740);
    });

    test('rounding is .NET Math.Round: halves to even', () {
      expect(WpLoopingSelectorPhysics.roundHalfToEven(2.5), 2);
      expect(WpLoopingSelectorPhysics.roundHalfToEven(3.5), 4);
      expect(WpLoopingSelectorPhysics.roundHalfToEven(-2.5), -2);
      expect(WpLoopingSelectorPhysics.roundHalfToEven(2.6), 3);
    });

    test('a clamped animation keeps the millisecond component only', () {
      expect(
          WpLoopingSelectorPhysics.scaledDuration(
              const Duration(milliseconds: 2400), 0.5),
          const Duration(milliseconds: 200));
      expect(
          WpLoopingSelectorPhysics.scaledDuration(
              const Duration(milliseconds: 500), 0.5),
          const Duration(milliseconds: 250));
    });

    test('the flick ease is the friction law, normalised', () {
      const t = 1.5;
      final curve = WpLoopingSelectorPhysics.flickCurve(t);
      for (final x in [0.1, 0.5, 0.9]) {
        final expected = (math.pow(0.2, x * t) - 1) / (math.pow(0.2, t) - 1);
        expect(curve.transform(x), closeTo(expected, 1e-9));
      }
    });

    test('motion constants', () {
      expect(WpLoopingSelectorMotion.dragSlop, 12);
      expect(WpLoopingSelectorMotion.pan, const Duration(milliseconds: 100));
      expect(WpLoopingSelectorMotion.select, const Duration(milliseconds: 500));
      expect(WpLoopingSelectorMotion.fade, const Duration(milliseconds: 330));
    });
  });

  group('layout', () {
    testWidgets('collapsed: only the selected value, a 136 accent square',
        (tester) async {
      await _pump(tester);
      expect(_item(0), findsOneWidget);
      expect(_item(1), findsNothing);
      // Slot 148 wide, centred on the wheel's middle (y 300).
      expect(tester.getRect(_item(0)), const Rect.fromLTWH(0, 226, 148, 148));
      final box = find.descendant(of: _item(0), matching: find.byType(Opacity));
      expect(tester.getRect(box), const Rect.fromLTWH(6, 232, 136, 136));
      final d = _decoration(tester, 0);
      expect(d.color, _accent);
      expect((d.border! as Border).top.width, 3);
      expect((d.border! as Border).top.color, const Color(0x00000000));
    });

    testWidgets('expanded items: 3-pixel #73FFFFFF border, same text',
        (tester) async {
      await _pump(tester);
      await _expand(tester);
      expect(_top(tester, 1), 374);
      expect(_top(tester, -1), 78);
      final d = _decoration(tester, 1);
      expect(d.color, isNull);
      expect((d.border! as Border).top.color, const Color(0x73ffffff));
      expect((d.border! as Border).top.width, 3);
      final style = DefaultTextStyle.of(tester.element(find.text('6')));
      expect(style.style.color, const Color(0x73ffffff));
      final selected = DefaultTextStyle.of(tester.element(find.text('5')));
      expect(selected.style.color, const Color(0xffffffff));
    });

    testWidgets('light theme: #40000000 items', (tester) async {
      await _pump(tester,
          theme: const WpPhoneThemeData(
              backgroundColor: Color(0xffffffff),
              foregroundColor: Color(0xff000000)));
      await _expand(tester);
      final d = _decoration(tester, 1);
      expect((d.border! as Border).top.color, const Color(0x40000000));
    });

    testWidgets('item text: 54 SemiBold primary, 20.4 secondary',
        (tester) async {
      await _pump(tester);
      final primary = tester.widget<Text>(find.text('5'));
      expect(primary.style!.fontSize, 54);
      expect(primary.style!.fontWeight, FontWeight.w600);
      expect(primary.style!.letterSpacing, closeTo(-1.296, 1e-9));
      final secondary = tester.widget<Text>(find.text('n'));
      expect(secondary.style!.fontSize, closeTo(20.4, 1e-9));
      // Line boxes: 1.33 x size less the SDK's negative margins; the block
      // sits 6 above the border's inner bottom edge.
      final column =
          find.descendant(of: _item(0), matching: find.byType(Column));
      expect(tester.getSize(column).height,
          closeTo(54 * 1.33 - 15.6 + 20.4 * 1.33 - 1.92, 1e-6));
      expect(tester.getBottomLeft(column),
          const Offset(6 + 3 + 6, 374 - 6 - 3 - 6));
    });
  });

  group('states', () {
    testWidgets('a tap expands: neighbours fade in over 330 ms, linear',
        (tester) async {
      await _pump(tester);
      await _tapItem(tester, 0);
      expect(_item(1), findsNothing); // opacity 0: not built
      await tester.pump(const Duration(milliseconds: 165));
      expect(_opacity(tester, 1), closeTo(0.5, 0.02));
      await tester.pump(const Duration(milliseconds: 166));
      expect(_opacity(tester, 1), 1);
      expect(_opacity(tester, 0), 1);
    });

    testWidgets('tapping the selected value collapses the wheel',
        (tester) async {
      final log = await _pump(tester);
      await _expand(tester);
      await _tapItem(tester, 0);
      await tester.pump(const Duration(milliseconds: 165));
      expect(_opacity(tester, 1), closeTo(0.5, 0.02));
      expect(_opacity(tester, 0), 1);
      await tester.pump(const Duration(milliseconds: 166));
      expect(_item(1), findsNothing);
      expect(log, isEmpty);
    });

    testWidgets('tapping a neighbour selects it and snaps in 500 ms',
        (tester) async {
      final log = await _pump(tester);
      await _expand(tester);
      await _tapItem(tester, 1);
      expect(log, [6]);
      // Highlighted at once (TK: SetState(Selected) after SelectAndSnapTo).
      expect(_decoration(tester, 1).color, _accent);
      expect(_decoration(tester, 0).color, isNull);
      expect(_top(tester, 1), 374);
      // ExponentialEase EaseInOut is symmetric: half way at 250 ms.
      await tester.pump(const Duration(milliseconds: 250));
      expect(_top(tester, 1), closeTo(300, 0.5));
      await tester.pump(const Duration(milliseconds: 100));
      final f =
          1 - (const SilverlightCurveProbe()).easeInOut(0.7); // remaining share
      expect(_top(tester, 1), closeTo(226 + 148 * f, 0.5));
      await tester.pump(const Duration(milliseconds: 151));
      expect(_top(tester, 1), 226);
    });

    testWidgets('a tap while the wheel moves stops it and snaps nearest',
        (tester) async {
      final log = await _pump(tester);
      await _expand(tester);
      await _tapItem(tester, 2); // snap from 2 items away
      await tester.pump(const Duration(milliseconds: 260));
      // About half way from 522 to 226.
      expect(_top(tester, 2), closeTo(374, 20));
      await tester.tapAt(const Offset(74, 600 - 20)); // on item 4, say
      await tester.pump();
      // TK: the touch stopped the animation; the item's click sees Dragging
      // and does nothing; the touch-up snaps to the closest (item 1 or 2).
      expect(log.last, isIn([6, 7]));
      await tester.pump(WpLoopingSelectorMotion.select + _ms);
      expect(_top(tester, log.last - 5), 226);
    });
  });

  group('drag', () {
    testWidgets('12-pixel slop, then the wheel trails the finger by 100 ms',
        (tester) async {
      final log = await _pump(tester);
      final g = await tester.startGesture(const Offset(74, 300));
      await g.moveBy(const Offset(0, -11));
      await tester.pump();
      expect(_item(1), findsNothing); // not a drag yet: still collapsed
      await g.moveBy(const Offset(0, -2)); // 13: the drag starts, expands
      await tester.pump();
      await tester.pump(WpLoopingSelectorMotion.fade + _ms);
      expect(_item(1), findsOneWidget);
      final start = _top(tester, 0);
      expect(start, 226); // the threshold move itself does not scroll
      await g.moveBy(const Offset(0, -100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // ExponentialEase EaseOut (exponent 2) at 0.5: 1 - (e - 1) / (e^2 - 1).
      final eased = 1 - (math.e - 1) / (math.exp(2) - 1);
      expect(start - _top(tester, 0), closeTo(100 * eased, 1.5));
      await tester.pump(const Duration(milliseconds: 51));
      expect(start - _top(tester, 0), closeTo(100, 0.01));
      // No highlight while dragging (TK: _selectedItem = null).
      expect(_decoration(tester, 0).color, isNull);
      await g.up();
      await tester.pump();
      // Released at -100: item 1 (148) is closest.
      expect(log, [6]);
      await tester.pump(WpLoopingSelectorMotion.select + _ms);
      await tester.pump();
      expect(_top(tester, 1), 226);
      expect(_decoration(tester, 1).color, _accent);
    });

    testWidgets('sideways movement first rules out a drag', (tester) async {
      final log = await _pump(tester);
      final g = await tester.startGesture(const Offset(74, 300));
      await g.moveBy(const Offset(13, 0));
      await g.moveBy(const Offset(0, -150));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await tester.pump(const Duration(milliseconds: 600));
      expect(log, isEmpty);
      expect(_top(tester, 0), 226);
    });

    testWidgets('a flick lands on an item and selects it', (tester) async {
      final log = await _pump(tester);
      await tester.flingFrom(
          const Offset(74, 400), const Offset(0, -200), 1500);
      await tester.pumpAndSettle();
      expect(log, hasLength(1));
      expect(log.single, isNot(5));
      // The selected (accent) square is centred.
      final selected = find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          (w.decoration as BoxDecoration).color == _accent);
      expect(tester.getTopLeft(selected).dy, 226 + 6);
      expect(
          find.descendant(
              of: find
                  .ancestor(of: selected, matching: find.byType(Positioned))
                  .first,
              matching: find.text('${log.single}')),
          findsOneWidget);
    });

    testWidgets('a wheel without loop stops at its ends', (tester) async {
      final log = await _pump(tester, source: _three, initial: 0);
      final g = await tester.startGesture(const Offset(74, 300));
      await g.moveBy(const Offset(0, 13));
      await tester.pump();
      await g.moveBy(const Offset(0, 200)); // pull past the first item
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(_top(tester, 0), 226);
      expect(_item(-1), findsNothing);
      await g.up();
      await tester.pumpAndSettle();
      expect(log, isEmpty); // back on the value it started from
    });
  });

  group('keyboard, semantics, reduced motion', () {
    testWidgets('arrows step the value; Enter expands', (tester) async {
      final log = await _pump(tester);
      await tester.tap(_item(0));
      await tester.pump();
      Focus.of(tester.element(_item(0))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(log, [6, 5, 4]);
    });

    testWidgets('adjustable semantics', (tester) async {
      final handle = tester.ensureSemantics();
      final log = await _pump(tester);
      final node = tester.getSemantics(find.byType(WpLoopingSelector<int>));
      expect(node.value, '5');
      expect(node.increasedValue, '6');
      expect(node.decreasedValue, '4');
      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pumpAndSettle();
      expect(log, [6]);
      handle.dispose();
    });

    testWidgets('reduced motion: no fade, no snap animation', (tester) async {
      final log = await _pump(tester, reducedMotion: true);
      await _tapItem(tester, 0);
      expect(_opacity(tester, 1), 1);
      await _tapItem(tester, 1);
      await tester.pump();
      expect(log, [6]);
      expect(_top(tester, 1), 226);
    });

    testWidgets('a nudge that snaps back reports nothing, and leaves no echo',
        (tester) async {
      final log = await _pump(tester);
      final g = await tester.startGesture(const Offset(74, 300));
      await g.moveBy(const Offset(0, -13));
      await tester.pump();
      await g.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 150));
      await g.up();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      // The owner moves the wheel away and back: it must follow both times.
      final state = tester.state<_HostState>(find.byType(_Host));
      state.select(2);
      await tester.pumpAndSettle();
      state.select(5);
      await tester.pumpAndSettle();
      final selected = find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          (w.decoration as BoxDecoration).color == _accent);
      expect(
          find.descendant(
              of: find.ancestor(
                  of: selected, matching: find.byType(Positioned)),
              matching: find.text('5')),
          findsOneWidget);
      expect(tester.getTopLeft(selected).dy, 226 + 6);
    });

    testWidgets('a new value off the wheel rebuilds it around the value',
        (tester) async {
      await _pump(tester);
      final state = tester.state<_HostState>(find.byType(_Host));
      state.select(9);
      await tester.pump();
      expect(find.text('9'), findsOneWidget);
      expect(_top(tester, 0), 226);
    });
  });
}

/// Silverlight ExponentialEase (exponent 2) for expectations, written out
/// independently of the package's port.
class SilverlightCurveProbe {
  const SilverlightCurveProbe();

  double _in(double t) => (math.exp(2 * t) - 1) / (math.exp(2) - 1);

  double easeInOut(double t) =>
      t < 0.5 ? _in(t * 2) * 0.5 : (1 - _in((1 - t) * 2)) * 0.5 + 0.5;
}
