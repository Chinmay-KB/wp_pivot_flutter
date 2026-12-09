// WpExpanderView: the Toolkit template's layout and its expand/collapse
// motion.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_expander_view.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _quadOut = SilverlightEasing.quadratic();
const _quadInOut =
    SilverlightEasing.quadratic(mode: SilverlightEasingMode.easeInOut);

Widget _host(Widget child,
    {bool reduceMotion = false,
    TextDirection direction = TextDirection.ltr,
    WpPhoneThemeData theme = const WpPhoneThemeData.dark()}) {
  return MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: MediaQueryData(
            size: const Size(480, 800), disableAnimations: reduceMotion),
        child: WpPhoneTheme(
          data: theme,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 480, child: child),
          ),
        ),
      ),
    ),
  );
}

Widget _view({
  bool? expanded,
  ValueChanged<bool>? onChanged,
  bool nonExpandable = false,
  bool enabled = true,
  int items = 3,
}) =>
    WpExpanderView(
      key: const Key('view'),
      enabled: enabled,
      semanticLabel: 'thread',
      expanded: expanded,
      onExpansionChanged: onChanged,
      nonExpandable: nonExpandable,
      nonExpandableHeader: const SizedBox(key: Key('nonexp'), height: 70),
      header: const SizedBox(key: Key('header'), height: 60),
      expander: const SizedBox(key: Key('expander'), height: 50),
      items: [
        for (var i = 0; i < items; i++)
          SizedBox(key: Key('item$i'), height: 40),
      ],
    );

Rect _line(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(find.byKey(WpExpanderView.lineKey));
  final size = tester.getSize(find.byKey(WpExpanderView.lineKey));
  return (paint.painter! as WpExpanderLinePainter).lineRect(size);
}

double _canvasHeight(WidgetTester tester) =>
    tester.getSize(find.byKey(WpExpanderView.itemsKey)).height;

double _itemOffset(WidgetTester tester, int i) => tester
    .widget<Transform>(find.byKey(WpExpanderView.itemKey(i)))
    .transform
    .getTranslation()
    .y;

double _itemOpacity(WidgetTester tester, int i) => tester
    .widget<Opacity>(find
        .ancestor(
            of: find.byKey(WpExpanderView.itemKey(i)),
            matching: find.byType(Opacity))
        .first)
    .opacity;

void main() {
  testWidgets(
      'collapsed: header, expander 52 in, line at 41 from the '
      'expander row', (tester) async {
    await tester.pumpWidget(_host(_view()));
    expect(tester.getTopLeft(find.byKey(const Key('header'))), Offset.zero);
    expect(tester.getTopLeft(find.byKey(const Key('expander'))),
        const Offset(52, 60));
    expect(tester.getSize(find.byKey(const Key('view'))).height, 110);
    expect(_canvasHeight(tester), 0);
    expect(_line(tester), const Rect.fromLTRB(41, 60, 44, 110));
    final paint =
        tester.widget<CustomPaint>(find.byKey(WpExpanderView.lineKey));
    expect((paint.painter! as WpExpanderLinePainter).color,
        const Color(0x99ffffff));
  });

  testWidgets('a tap expands: items 52 in, line down to the last item',
      (tester) async {
    await tester.pumpWidget(_host(_view()));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 120);
    expect(tester.getTopLeft(find.byKey(const Key('item0'))),
        const Offset(52, 110));
    expect(tester.getTopLeft(find.byKey(const Key('item2'))),
        const Offset(52, 190));
    expect(tester.getSize(find.byKey(const Key('view'))).height, 230);
    expect(_line(tester), const Rect.fromLTRB(41, 60, 44, 230));
    await tester.tap(find.byKey(const Key('expander')));
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 0);
  });

  testWidgets('expanding: 150 ms quadratic growth, items drop 35 ms apart',
      (tester) async {
    await tester.pumpWidget(_host(_view()));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pump(); // t = 0
    await tester.pump(const Duration(milliseconds: 75));
    expect(_canvasHeight(tester), closeTo(120 * _quadOut.transform(0.5), 1e-6));
    // Item 0 falls from -150, landing at 225 ms; item 1 fades from 110 ms.
    expect(_itemOffset(tester, 0),
        closeTo(-150 + 150 * _quadOut.transform(75 / 225), 1e-6));
    expect(_itemOpacity(tester, 0), 0);
    await tester.pump(const Duration(milliseconds: 75)); // 150
    expect(_canvasHeight(tester), 120);
    expect(
        _itemOpacity(tester, 0), closeTo(_quadOut.transform(75 / 175), 1e-6));
    expect(
        _itemOpacity(tester, 1), closeTo(_quadOut.transform(40 / 175), 1e-6));
    expect(_itemOffset(tester, 1),
        closeTo(-150 + 150 * _quadOut.transform(150 / 260), 1e-6));
    await tester.pump(const Duration(milliseconds: 160)); // 310
    expect(_itemOffset(tester, 1), 0);
    expect(_itemOpacity(tester, 1), 1);
    expect(_itemOffset(tester, 2), 0, reason: 'lands at 225 + 70 ms');
    // The last item fades in until 250 + 35 x 2 = 320 ms.
    expect(_itemOpacity(tester, 2), lessThan(1));
    await tester.pump(const Duration(milliseconds: 11));
    expect(_itemOpacity(tester, 2), 1);
  });

  testWidgets('collapsing: shrinks, fades and lifts 35 px over 150 ms',
      (tester) async {
    await tester.pumpWidget(_host(_view()));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('header')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final e = _quadInOut.transform(50 / 150);
    expect(_canvasHeight(tester), closeTo(120 * (1 - e), 1e-6));
    final canvasOpacity = tester
        .widget<Opacity>(find
            .ancestor(
                of: find.byKey(WpExpanderView.itemsKey),
                matching: find.byType(Opacity))
            .first)
        .opacity;
    expect(canvasOpacity, closeTo(1 - e, 1e-6));
    // The items are drawn 35 x e higher, unclipped.
    expect(tester.getTopLeft(find.byKey(const Key('item0'))).dy,
        closeTo(110 - 35 * e, 1e-6));
    await tester.pump(const Duration(milliseconds: 101));
    expect(_canvasHeight(tester), 0);
  });

  testWidgets('reduced motion: no animation', (tester) async {
    await tester.pumpWidget(_host(_view(), reduceMotion: true));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pump();
    expect(_canvasHeight(tester), 120);
    expect(_itemOffset(tester, 0), 0);
  });

  testWidgets('controlled: reports taps, shows the given state',
      (tester) async {
    final calls = <bool>[];
    await tester
        .pumpWidget(_host(_view(expanded: false, onChanged: calls.add)));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pumpAndSettle();
    expect(calls, [true]);
    expect(_canvasHeight(tester), 0, reason: 'the parent did not change it');
    await tester.pumpWidget(_host(_view(expanded: true, onChanged: calls.add)));
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 120);
  });

  testWidgets('non-expandable: its own header, no line, taps do nothing',
      (tester) async {
    await tester.pumpWidget(_host(_view(nonExpandable: true)));
    expect(find.byKey(const Key('nonexp')), findsOneWidget);
    expect(find.byKey(const Key('header')), findsNothing);
    expect(find.byKey(WpExpanderView.lineKey), findsNothing);
    expect(tester.getSize(find.byKey(const Key('view'))).height, 70);
    await tester.tap(find.byKey(const Key('nonexp')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('view'))).height, 70);
    expect(find.byKey(const Key('item0')), findsNothing);
  });

  testWidgets('keyboard: Space and Enter toggle', (tester) async {
    await tester.pumpWidget(_host(_view()));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 120);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 0);
  });

  testWidgets('disabled: taps do not toggle', (tester) async {
    await tester.pumpWidget(_host(_view(enabled: false)));
    await tester.tap(find.byKey(const Key('header')));
    await tester.pumpAndSettle();
    expect(_canvasHeight(tester), 0);
  });

  testWidgets('semantics: a button with its expanded state', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(_view()));
    SemanticsData data() => tester
        .getSemantics(find.byKey(WpExpanderView.headerKey))
        .getSemanticsData();
    // ignore: deprecated_member_use
    expect(data().hasFlag(SemanticsFlag.isButton), isTrue);
    // ignore: deprecated_member_use
    expect(data().hasFlag(SemanticsFlag.hasExpandedState), isTrue);
    // ignore: deprecated_member_use
    expect(data().hasFlag(SemanticsFlag.isExpanded), isFalse);
    expect(data().label, 'thread');
    await tester.tap(find.byKey(const Key('header')));
    await tester.pumpAndSettle();
    // ignore: deprecated_member_use
    expect(data().hasFlag(SemanticsFlag.isExpanded), isTrue);
    handle.dispose();
  });

  testWidgets('right to left: line and content from the right edge',
      (tester) async {
    await tester.pumpWidget(_host(_view(), direction: TextDirection.rtl));
    expect(tester.getTopRight(find.byKey(const Key('expander'))),
        const Offset(428, 60));
    expect(_line(tester), const Rect.fromLTRB(436, 60, 439, 110));
  });

  testWidgets('light theme line', (tester) async {
    await tester.pumpWidget(_host(_view(),
        theme: const WpPhoneThemeData(
            backgroundColor: Color(0xffffffff),
            foregroundColor: Color(0xff000000))));
    final paint =
        tester.widget<CustomPaint>(find.byKey(WpExpanderView.lineKey));
    expect((paint.painter! as WpExpanderLinePainter).color,
        const Color(0x66000000));
  });

  test('stagger helpers match the Toolkit key times', () {
    expect(WpExpanderViewMotion.dropOffset(3, 0), -150);
    expect(WpExpanderViewMotion.dropOffset(3, 225 + 105), 0);
    expect(WpExpanderViewMotion.dropOpacity(3, 75 + 105), 0);
    expect(WpExpanderViewMotion.dropOpacity(3, 250 + 105), 1);
    expect(WpExpanderViewMotion.expand(1).inMilliseconds, 250);
    expect(WpExpanderViewMotion.expand(4).inMilliseconds, 355);
    expect(WpExpanderViewMotion.expand(0).inMilliseconds, 250);
  });
}
