// WpListPicker: the SDK ComboBox's geometry, the in-place expansion, the
// full-screen list and its Toolkit motion. Expected numbers are worked out
// from the SDK and Toolkit values by hand, not read back from the widget's
// constants, so changing a constant fails a test.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_list_picker.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _theme = WpPhoneThemeData();
const _light = WpPhoneThemeData(
  backgroundColor: Color(0xffffffff),
  foregroundColor: Color(0xff000000),
);

// One ComboBoxItem: 10 + 19 padding and a 24.312 px line at 1.33.
const _itemHeight = 61.33496;
const _colours = ['red', 'green', 'blue', 'yellow'];
const _many = ['a1', 'b2', 'c3', 'd4', 'e5', 'f6', 'g7', 'h8'];

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  WpPhoneThemeData theme = _theme,
  bool reducedMotion = false,
}) async {
  tester.view.physicalSize = const Size(480, 800);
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
          child: SizedBox(
            width: 456,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                child,
                const SizedBox(key: ValueKey('below'), height: 10),
              ],
            ),
          ),
        ),
      ),
    ),
  ));
}

class _Host extends StatefulWidget {
  const _Host(this.items, this.initial, this.log,
      {super.key, this.header = 'colour', this.placeholder});
  final List<String> items;
  final String? initial;
  final List<String> log;
  final String? header;
  final String? placeholder;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String? value = widget.initial;
  @override
  Widget build(BuildContext context) => WpListPicker<String>(
        header: widget.header,
        placeholderText: widget.placeholder,
        items: widget.items,
        value: value,
        onChanged: (v) => setState(() {
          widget.log.add(v);
          value = v;
        }),
      );
}

final _box = find.byKey(WpListPicker.boxKey);

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_box).decoration! as BoxDecoration;

Color? _textColor(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color;

double _innerHeight(WidgetTester tester) => tester.getSize(_box).height - 6;

void main() {
  group('in place', () {
    testWidgets('closed: header, gap, border box and text position',
        (tester) async {
      await _pump(tester, _Host(_colours, 'blue', []));
      final header = tester.getRect(find.byKey(WpListPicker.headerKey));
      expect(header.top, 0);
      // HeaderContentPresenterStyle 16 x 1.2, Segoe line 1.33: 25.536,
      // rounded by layout rounding.
      expect(header.height, 26);
      expect(tester.widget<Text>(find.text('colour')).style!.fontSize,
          moreOrLessEquals(19.2));
      final box = tester.getRect(_box);
      // Header margin -4.5 against the 9.5 overhang: 6 px.
      expect(box.top, 32);
      // ComboBoxItemMinHeight 33.5 + 2 x 2.5 border: 46 px.
      expect(box.height, moreOrLessEquals(46));
      expect(box.width, 456);
      final border = _decoration(tester).border! as Border;
      expect(border.top.width, 3);
      expect(border.top.color, _theme.foregroundColor);
      // The bottom overhang (9.5 -> 11) before the next widget.
      expect(tester.getTopLeft(find.byKey(const ValueKey('below'))).dy,
          moreOrLessEquals(box.bottom + 11, epsilon: 0.01));
      // The selected item's text sits where the FlyoutButton's would:
      // 0.8 -> 1 below the border, 6.5 -> 8 from its left.
      final text = tester.getTopLeft(find.text('blue'));
      expect(text.dx, moreOrLessEquals(box.left + 3 + 8));
      expect(text.dy, moreOrLessEquals(box.top + 3 + 1, epsilon: 0.01));
      final style = tester.widget<Text>(find.text('blue')).style!;
      expect(style.fontSize, moreOrLessEquals(24.312));
      expect(style.fontWeight, FontWeight.w400);
      expect(style.color, _theme.foregroundColor);
    });

    testWidgets('no header: overhang above', (tester) async {
      await _pump(tester, _Host(_colours, 'red', [], header: null));
      expect(tester.getRect(_box).top, 11);
    });

    testWidgets('opens over 250 ms with ExponentialEase InOut 6',
        (tester) async {
      await _pump(tester, _Host(_colours, 'green', []));
      await tester.tap(_box);
      await tester.pump();
      // A quarter of the way: 0.5 * easeIn(0.5) for exponent 6.
      await tester.pump(const Duration(microseconds: 62500));
      expect(_innerHeight(tester), moreOrLessEquals(44.89292, epsilon: 0.01));
      // Not done just before 250 ms, done at 250 ms.
      // At 240 ms: 0.5 + 0.5 * easeOut(0.92).
      await tester.pump(const Duration(microseconds: 177500));
      expect(_innerHeight(tester), moreOrLessEquals(246.18, epsilon: 0.01));
      await tester.pump(const Duration(milliseconds: 10));
      // ItemsPresenter margin 1 + 4 items.
      expect(_innerHeight(tester), moreOrLessEquals(246.33984, epsilon: 0.01));
      // Items stack from the top.
      final box = tester.getRect(_box);
      for (var i = 0; i < 4; i++) {
        expect(tester.getTopLeft(find.byKey(WpListPicker.itemKey(i))).dy,
            moreOrLessEquals(box.top + 3 + 1 + i * _itemHeight, epsilon: 0.01));
      }
      // The widget below moved down with the box.
      expect(tester.getTopLeft(find.byKey(const ValueKey('below'))).dy,
          moreOrLessEquals(box.bottom + 11, epsilon: 0.01));
    });

    testWidgets('open colours: white box, accent border, accent selection',
        (tester) async {
      await _pump(tester, _Host(_colours, 'green', []));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      final decoration = _decoration(tester);
      expect(decoration.color, const Color(0xffffffff));
      expect((decoration.border! as Border).top.color, _theme.accentColor);
      expect(_textColor(tester, 'green'), _theme.accentColor);
      expect(_textColor(tester, 'red'), const Color(0xff000000));
      expect(_textColor(tester, 'yellow'), const Color(0xff000000));
    });

    testWidgets('closed offset follows the selected item', (tester) async {
      await _pump(tester, _Host(_colours, 'yellow', []));
      final box = tester.getRect(_box);
      expect(tester.getTopLeft(find.text('yellow')).dy,
          moreOrLessEquals(box.top + 4, epsilon: 0.01));
      // The first item is 3 items and its 10 px padding above it.
      expect(tester.getTopLeft(find.text('red')).dy,
          moreOrLessEquals(box.top + 4 - 3 * _itemHeight, epsilon: 0.01));
      // Half way through opening the offset is half undone (InOut is 0.5
      // at the midpoint).
      await tester.tap(_box);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 125));
      final offset = -(3 * _itemHeight + 10);
      expect(tester.getTopLeft(find.text('red')).dy,
          moreOrLessEquals(box.top + 4 + offset * 0.5 + 10, epsilon: 0.01));
    });

    testWidgets('picking an item reports it and closes over 200 ms',
        (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_colours, 'green', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.tap(find.text('blue'));
      await tester.pump();
      expect(log, ['blue']);
      // Closed state at once: transparent box, foreground border.
      expect(_decoration(tester).color, const Color(0x00000000));
      await tester.pump(const Duration(milliseconds: 50));
      expect(_innerHeight(tester), moreOrLessEquals(241.44692, epsilon: 0.01));
      await tester.pump(const Duration(milliseconds: 150));
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
      final box = tester.getRect(_box);
      expect(tester.getTopLeft(find.text('blue')).dy,
          moreOrLessEquals(box.top + 4, epsilon: 0.01));
    });

    testWidgets('picking the selected item reports nothing', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_colours, 'green', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.tap(find.text('green'));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
    });

    testWidgets('a tap elsewhere collapses without a change', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_colours, 'green', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(470, 700));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
    });

    testWidgets('Back collapses without a change', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_colours, 'green', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
      expect(find.byKey(WpListPicker.boxKey), findsOneWidget);
    });

    testWidgets('pressed: accent fill and white text', (tester) async {
      await _pump(tester, _Host(_colours, 'green', []));
      final gesture = await tester.startGesture(tester.getCenter(_box));
      await tester.pump();
      expect(_decoration(tester).color, _theme.accentColor);
      expect((_decoration(tester).border! as Border).top.color,
          _theme.foregroundColor);
      expect(_textColor(tester, 'green'), const Color(0xffffffff));
      await gesture.cancel();
      await tester.pump();
      expect(_decoration(tester).color, const Color(0x00000000));
    });

    testWidgets('placeholder, dark and light', (tester) async {
      await _pump(tester, _Host(_colours, null, [], placeholder: 'pick one'));
      final box = tester.getRect(_box);
      final at = tester.getTopLeft(find.byKey(WpListPicker.placeholderKey));
      expect(at.dx, box.left + 3 + 8);
      expect(at.dy, box.top + 3 + 1);
      // PhoneTextMidColor.
      expect(_textColor(tester, 'pick one'), const Color(0x99ffffff));
      await _pump(tester, _Host(_colours, null, [], placeholder: 'pick one'),
          theme: _light);
      expect(_textColor(tester, 'pick one'), const Color(0x73000000));
      // Header: PhoneMidBrush.
      expect(_textColor(tester, 'colour'), const Color(0x73000000));
    });

    testWidgets('disabled: PhoneBaseLow border, text and header; no open',
        (tester) async {
      await _pump(
          tester,
          const WpListPicker<String>(
              header: 'off', items: _colours, value: 'red', onChanged: null));
      expect((_decoration(tester).border! as Border).top.color,
          const Color(0x73ffffff));
      expect(_textColor(tester, 'red'), const Color(0x73ffffff));
      expect(_textColor(tester, 'off'), const Color(0x73ffffff));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
    });

    testWidgets('five items expand in place, six open the list',
        (tester) async {
      await _pump(tester, _Host(const ['1', '2', '3', '4', '5'], '1', []));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsNothing);
      expect(_innerHeight(tester), moreOrLessEquals(307.6748, epsilon: 0.01));

      await _pump(
          tester,
          _Host(const ['1', '2', '3', '4', '5', '6'], '1', [],
              key: const ValueKey(6)));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsOneWidget);
    });

    testWidgets('keyboard: Enter opens, arrows pick, Escape closes',
        (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_colours, 'green', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_innerHeight(tester), greaterThan(200));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(log, ['blue', 'yellow', 'blue']);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
    });

    testWidgets('semantics: a button that expands', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _Host(_colours, 'green', []));
      final node = tester.getSemantics(find.byType(WpListPicker<String>));
      // isSemantics replaces containsSemantics after 3.40; the package
      // supports 3.22.
      expect(
          node,
          // ignore: deprecated_member_use
          containsSemantics(
            label: 'colour',
            value: 'green',
            isButton: true,
            hasExpandedState: true,
            isExpanded: false,
            hasTapAction: true,
          ));
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(
          tester.getSemantics(find.byType(WpListPicker<String>)),
          // ignore: deprecated_member_use
          containsSemantics(hasExpandedState: true, isExpanded: true));
      expect(find.bySemanticsLabel('yellow'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('reduced motion: opens and closes at once', (tester) async {
      await _pump(tester, _Host(_colours, 'green', []), reducedMotion: true);
      await tester.tap(_box);
      await tester.pump();
      expect(_innerHeight(tester), moreOrLessEquals(246.33984, epsilon: 0.01));
      await tester.tap(find.text('red'));
      await tester.pump();
      expect(_innerHeight(tester), moreOrLessEquals(40, epsilon: 0.01));
    });
  });

  group('full mode', () {
    testWidgets('the field: FlyoutButton text, placeholder opacity',
        (tester) async {
      await _pump(tester, _Host(_many, 'c3', []));
      final box = tester.getRect(_box);
      expect(box.height, 46);
      final value = tester.getTopLeft(find.byKey(WpListPicker.valueKey));
      expect(value.dx, box.left + 3 + 8);
      expect(value.dy, box.top + 3 + 1);
      expect(tester.widget<Text>(find.byKey(WpListPicker.valueKey)).data, 'c3');

      await _pump(tester,
          _Host(_many, null, [], placeholder: 'none', key: const ValueKey(1)));
      // ComboBoxFlyoutListPlaceholderTextOpacity: 0.6 dark.
      expect(
          tester
              .widget<Opacity>(find.ancestor(
                  of: find.byKey(WpListPicker.valueKey),
                  matching: find.byType(Opacity)))
              .opacity,
          0.6);
      await _pump(tester,
          _Host(_many, null, [], placeholder: 'none', key: const ValueKey(2)),
          theme: _light);
      expect(
          tester
              .widget<Opacity>(find.ancestor(
                  of: find.byKey(WpListPicker.valueKey),
                  matching: find.byType(Opacity)))
              .opacity,
          0.45);
    });

    testWidgets('the list: title, items, selection', (tester) async {
      await _pump(tester, _Host(_many, 'b2', []));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      final page = find.byKey(WpListPicker.flyoutKey);
      expect(tester.widget<Material>(page).color, const Color(0xff1f1f1f));
      final title = find.byKey(WpListPicker.flyoutTitleKey);
      expect(tester.widget<Text>(title).data, 'COLOUR');
      // PickerFlyoutContentPanelPortraitThemeMargin 19,37 -> 23,44.
      expect(tester.getTopLeft(title), const Offset(23, 44));
      final titleStyle = tester.widget<Text>(title).style!;
      expect(titleStyle.fontSize, moreOrLessEquals(21.768));
      expect(titleStyle.fontWeight, FontWeight.w600);
      expect(titleStyle.letterSpacing, moreOrLessEquals(0.32652));
      // Title line 26, margin 32.5 -> 39: the list starts at 109.
      expect(tester.getTopLeft(find.byKey(WpListPicker.flyoutItemKey(0))),
          const Offset(23, 109));
      // Item: 30.6 px SemiLight line + 19 -> 23 margin.
      expect(tester.getTopLeft(find.byKey(WpListPicker.flyoutItemKey(1))).dy,
          moreOrLessEquals(109 + 63.698, epsilon: 0.01));
      final item = tester.widget<Text>(find.text('a1')).style!;
      expect(item.fontSize, moreOrLessEquals(30.6));
      expect(item.fontWeight, FontWeight.w300);
      expect(item.color, _theme.foregroundColor);
      expect(_textColor(tester, 'b2'), _theme.accentColor);
    });

    testWidgets('light chrome', (tester) async {
      await _pump(tester, _Host(_many, 'b2', []), theme: _light);
      await tester.tap(_box);
      await tester.pumpAndSettle();
      expect(tester.widget<Material>(find.byKey(WpListPicker.flyoutKey)).color,
          const Color(0xffdddddd));
    });

    testWidgets('tapping an item picks it after the turn out', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_many, 'b2', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.tap(find.text('e5'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Still turning out.
      expect(find.byKey(WpListPicker.flyoutKey), findsOneWidget);
      expect(log, isEmpty);
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsNothing);
      expect(log, ['e5']);
      expect(tester.widget<Text>(find.byKey(WpListPicker.valueKey)).data, 'e5');
    });

    testWidgets('Back and Escape close without a change', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_many, 'b2', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsNothing);
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsNothing);
      expect(log, isEmpty);
    });

    testWidgets('elements wait edge on, then turn in one after another',
        (tester) async {
      await _pump(tester, _Host(_many, 'a1', []));
      await tester.tap(_box);
      await tester.pump();
      // Before the storyboard begins every element is hidden edge on.
      Opacity hidden(Finder f) => tester.widget<Opacity>(
          find.ancestor(of: f, matching: find.byType(Opacity)).first);
      expect(hidden(find.byKey(WpListPicker.flyoutTitleKey)).opacity, 0);
      expect(hidden(find.text('c3')).opacity, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Item 1 (element 2) is 40 ms into its turn.
      final transform = tester.widget<Transform>(find
          .ancestor(of: find.text('b2'), matching: find.byType(Transform))
          .first);
      final m = Matrix4.identity()
        ..setEntry(3, 2, -0.001)
        ..rotateX(-25.27944 * 3.141592653589793 / 180);
      for (var i = 0; i < 16; i++) {
        expect(transform.transform.storage[i],
            moreOrLessEquals(m.storage[i], epsilon: 1e-6));
      }
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(WpListPicker.flyoutItemKey(1)),
              matching: find.byType(Transform)),
          findsNothing);
    });

    testWidgets('keyboard: Enter opens the list, Enter picks', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_many, 'b2', log));
      await tester.tap(_box);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(WpListPicker.flyoutKey), findsOneWidget);
      // The selected item has focus; Tab moves to the next.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(log, ['c3']);
    });

    testWidgets('reduced motion: no turn', (tester) async {
      final log = <String>[];
      await _pump(tester, _Host(_many, 'b2', log), reducedMotion: true);
      await tester.tap(_box);
      await tester.pump();
      await tester.pump();
      expect(
          find.descendant(
              of: find.byKey(WpListPicker.flyoutItemKey(1)),
              matching: find.byType(Transform)),
          findsNothing);
      await tester.tap(find.text('d4'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(WpListPicker.flyoutKey), findsNothing);
      expect(log, ['d4']);
    });
  });

  group('motion values', () {
    test('Toolkit stagger', () {
      const ms = Duration(milliseconds: 1);
      double r(int t, int i, {bool closing = false}) =>
          WpListPickerMotion.flyoutRotation(ms * t, i, closing: closing);
      // Waiting edge on until its 30 ms slot.
      expect(r(59, 2), -90);
      expect(r(0, 0), -45);
      expect(r(100, 2), moreOrLessEquals(-25.27944, epsilon: 1e-4));
      expect(r(175, 0), moreOrLessEquals(-3.41362, epsilon: 1e-4));
      expect(r(350, 0), 0);
      // Closing: holds at 0 until its slot, then 0 -> 90 over 250 ms.
      expect(r(30, 1, closing: true), 0);
      expect(
          r(155, 1, closing: true), moreOrLessEquals(6.82724, epsilon: 1e-4));
      expect(r(280, 1, closing: true), 90);
      expect(WpListPickerMotion.flyoutDuration(4, closing: false),
          const Duration(milliseconds: 440));
      expect(WpListPickerMotion.flyoutDuration(4, closing: true),
          const Duration(milliseconds: 340));
    });

    test('threshold', () {
      expect(WpListPicker.itemCountThreshold, 5);
    });
  });
}
