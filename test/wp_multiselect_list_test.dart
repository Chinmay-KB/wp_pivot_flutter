// WpMultiselectList: the Toolkit MultiselectItem's layout, its hint and
// selection states, and the check box slide.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_buttons.dart';
import 'package:wp_pivot_flutter/src/wp_multiselect_list.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _accent = Color(0xff1ba1e2);
const _expIn8 = SilverlightEasing.exponential(
    exponent: 8, mode: SilverlightEasingMode.easeIn);
const _quadOut = SilverlightEasing.quadratic();

Widget _host(
  WpMultiselectController<String> controller, {
  List<String>? tapped,
  List<Set<String>>? changes,
  bool info = false,
  bool reduceMotion = false,
  WpPhoneThemeData theme = const WpPhoneThemeData.dark(),
  double? hintPanelHeight,
  bool enabled = true,
  Color? accentColor,
  TextDirection direction = TextDirection.ltr,
}) {
  return MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: MediaQueryData(
            size: const Size(480, 800), disableAnimations: reduceMotion),
        child: WpPhoneTheme(
          data: theme.copyWith(accentColor: _accent),
          child: WpMultiselectList<String>(
            controller: controller,
            hintPanelHeight: hintPanelHeight,
            enabled: enabled,
            accentColor: accentColor,
            items: const ['a', 'b', 'c'],
            onItemTap: tapped?.add,
            onSelectionChanged: changes?.add,
            itemInfoBuilder: info
                ? (context, item) =>
                    SizedBox(key: Key('info-$item'), width: 74, height: 20)
                : null,
            itemBuilder: (context, item) =>
                SizedBox(key: Key('content-$item'), height: 90),
          ),
        ),
      ),
    ),
  );
}

double _hintOpacity(WidgetTester tester, int i) =>
    tester.widget<Opacity>(find.byKey(WpMultiselectList.hintKey(i))).opacity;

Offset _contentOrigin(WidgetTester tester, String item) =>
    tester.getTopLeft(find.byKey(Key('content-$item'))) -
    tester.getTopLeft(find
        .byKey(WpMultiselectList.itemKey(const ['a', 'b', 'c'].indexOf(item))));

Offset _checkOrigin(WidgetTester tester, int i) =>
    tester.getTopLeft(find.byKey(WpMultiselectList.checkKey(i))) -
    tester.getTopLeft(find.byKey(WpMultiselectList.itemKey(i)));

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(480, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('closed: content 24 in, no check box, hint hidden',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c));
    expect(_contentOrigin(tester, 'a'), const Offset(24, 0));
    expect(find.byKey(WpMultiselectList.checkKey(0)), findsNothing);
    expect(_hintOpacity(tester, 0), 0);
    final hint = tester.getRect(find.byKey(WpMultiselectList.hintKey(0)));
    expect(hint, const Rect.fromLTWH(0, 0, 24, 90));
  });

  testWidgets('the item is at least 52 tall', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(MaterialApp(
      home: WpMultiselectList<String>(
        controller: c,
        items: const ['a'],
        itemBuilder: (context, item) => const SizedBox(height: 10),
      ),
    ));
    expect(tester.getSize(find.byKey(WpMultiselectList.itemKey(0))).height, 52);
  });

  testWidgets(
      'touching the edge shows the hint; lifting selects and opens '
      'every item', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    final changes = <Set<String>>[];
    await tester.pumpWidget(_host(c, changes: changes));
    final g = await tester.startGesture(const Offset(10, 40));
    await tester.pump(); // the hint starts on the touch
    await tester.pump(const Duration(milliseconds: 150));
    expect(_hintOpacity(tester, 0), closeTo(_quadOut.transform(0.5), 1e-6));
    await g.up();
    await tester.pump();
    expect(c.selectionEnabled, isTrue);
    expect(c.selected, {'a'});
    expect(changes, [
      {'a'}
    ]);
    // ClosedToOpened (items b, c) and ExposedToOpened (a): 150 ms slide.
    await tester.pump(const Duration(milliseconds: 75));
    final t = _expIn8.transform(0.5);
    expect(_contentOrigin(tester, 'b').dx, closeTo(24 + 62 * t, 1e-6));
    expect(_checkOrigin(tester, 1).dx, closeTo(24 - 58 * (1 - t), 1e-6));
    await tester.pump(const Duration(milliseconds: 76));
    expect(_contentOrigin(tester, 'b'), const Offset(86, 0));
    expect(_checkOrigin(tester, 1), const Offset(24, 0));
    expect(tester.getSize(find.byKey(WpMultiselectList.checkKey(1))),
        const Size(32, 32));
    await tester.pumpAndSettle();
    expect(_hintOpacity(tester, 0), 0);
  });

  testWidgets('the inner hint panel, over the content, also selects',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    final tapped = <String>[];
    await tester.pumpWidget(_host(c, tapped: tapped));
    await tester.tapAt(const Offset(30, 40));
    await tester.pump();
    expect(c.selected, {'a'});
    expect(tapped, isEmpty);
  });

  testWidgets('moving off the hint closes it without selecting',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c));
    final g = await tester.startGesture(const Offset(10, 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_hintOpacity(tester, 0), 1);
    await g.moveBy(const Offset(40, 0));
    await tester.pump();
    await g.up();
    await tester.pump(const Duration(milliseconds: 150));
    expect(_hintOpacity(tester, 0), closeTo(1 - _quadOut.transform(0.5), 1e-6));
    expect(c.selectionEnabled, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('selecting: taps toggle; unselecting the last closes all',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>(selectionEnabled: true);
    addTearDown(c.dispose);
    final tapped = <String>[];
    await tester.pumpWidget(_host(c, tapped: tapped));
    expect(_contentOrigin(tester, 'a'), const Offset(86, 0));
    await tester.tap(find.byKey(const Key('content-b')));
    await tester.pump();
    expect(c.selected, {'b'});
    expect(tapped, isEmpty);
    // The cover over the first 86 pixels and the check box also toggle.
    await tester.tapAt(
        tester.getTopLeft(find.byKey(WpMultiselectList.itemKey(2))) +
            const Offset(80, 60));
    await tester.pump();
    expect(c.selected, {'b', 'c'});
    await tester.tap(find.byKey(WpMultiselectList.checkKey(2)));
    await tester.pump();
    expect(c.selected, {'b'});
    await tester.tap(find.byKey(const Key('content-b')));
    await tester.pumpAndSettle();
    expect(c.selectionEnabled, isFalse);
    expect(_contentOrigin(tester, 'a'), const Offset(24, 0));
    expect(find.byKey(WpMultiselectList.checkKey(0)), findsNothing);
  });

  testWidgets('turning selection off clears it and slides back over 150 ms',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c));
    c.setSelected('a', true);
    c.setSelected('b', true);
    await tester.pumpAndSettle();
    c.selectionEnabled = false;
    expect(c.selected, isEmpty);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    // TK OpenedToClosed: 86 -> 24 with the ease-in on its own progress.
    final e = _expIn8.transform(0.5);
    expect(_contentOrigin(tester, 'a').dx, closeTo(86 - 62 * e, 1e-6));
    expect(_checkOrigin(tester, 0).dx, closeTo(24 - 58 * e, 1e-6));
    await tester.pump(const Duration(milliseconds: 76));
    expect(find.byKey(WpMultiselectList.checkKey(0)), findsNothing);
  });

  testWidgets('not selecting: a content tap is the item tap', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    final tapped = <String>[];
    await tester.pumpWidget(_host(c, tapped: tapped));
    await tester.tapAt(const Offset(240, 40));
    await tester.pump();
    expect(tapped, ['a']);
    expect(c.selectionEnabled, isFalse);
  });

  testWidgets('ContentInfo sits at the end and does not move', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c, info: true));
    expect(tester.getTopRight(find.byKey(const Key('info-a'))).dx, 480);
    c.selectionEnabled = true;
    await tester.pumpAndSettle();
    expect(tester.getTopRight(find.byKey(const Key('info-a'))).dx, 480);
  });

  testWidgets('check box colours (SDK CheckBox brushes)', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>(selectionEnabled: true);
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c));
    WpCheckBoxPainter painter() => tester
        .widget<CustomPaint>(find.byKey(WpMultiselectList.checkKey(0)))
        .painter! as WpCheckBoxPainter;
    // WpCheckBox's own square.
    expect(find.byType(WpCheckBoxSquare), findsNWidgets(3));
    expect(painter().borderColor, const Color(0xffffffff));
    expect(painter().fillColor, const Color(0x00000000));
    expect(painter().value, isFalse);
    final g = await tester.startGesture(
        tester.getCenter(find.byKey(WpMultiselectList.checkKey(0))));
    await tester.pump(const Duration(milliseconds: 200));
    expect(painter().fillColor, _accent);
    expect(painter().glyphColor, const Color(0xffffffff));
    await g.up();
    await tester.pump();
    expect(painter().value, isTrue);
    expect(painter().glyphRect!.size, const Size(23, 21));
    expect(
        painter().borderStrokeRect, const Rect.fromLTRB(1.5, 1.5, 30.5, 30.5));

    // Light: the SDK Light PhoneForegroundColor, #DE000000, from the theme
    // (the brushes WpCheckBox uses).
    await tester.pumpWidget(_host(c,
        theme: const WpPhoneThemeData(
            backgroundColor: Color(0xffffffff),
            foregroundColor: Color(0xde000000))));
    expect(painter().borderColor, const Color(0xde000000));
  });

  testWidgets('reduced motion: no slide', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c, reduceMotion: true));
    c.selectionEnabled = true;
    await tester.pump();
    expect(_contentOrigin(tester, 'a'), const Offset(86, 0));
  });

  testWidgets(
      'turning selection mode on with nothing selected reports '
      'nothing', (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    final changes = <Set<String>>[];
    await tester.pumpWidget(_host(c, changes: changes));
    c.selectionEnabled = true;
    await tester.pumpAndSettle();
    c.selectionEnabled = false;
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('HintPanelHeight sets the hint height; accentColor its colour',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(
        _host(c, hintPanelHeight: 40, accentColor: const Color(0xffa20025)));
    expect(tester.getRect(find.byKey(WpMultiselectList.hintKey(0))),
        const Rect.fromLTWH(0, 0, 24, 40));
    final box = tester.widget<ColoredBox>(find.descendant(
        of: find.byKey(WpMultiselectList.hintKey(0)),
        matching: find.byType(ColoredBox)));
    expect(box.color, const Color(0xffa20025));
    // Below the hint panel the touch reaches the content.
    final tapped = <String>[];
    await tester.pumpWidget(_host(c, hintPanelHeight: 40, tapped: tapped));
    await tester.tapAt(const Offset(10, 70));
    await tester.pump();
    expect(c.selectionEnabled, isFalse);
  });

  testWidgets('right to left: content and check box from the right edge',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    await tester.pumpWidget(_host(c, direction: TextDirection.rtl));
    expect(tester.getTopRight(find.byKey(const Key('content-a'))).dx, 456);
    expect(tester.getRect(find.byKey(WpMultiselectList.hintKey(0))).right, 480);
    c.selectionEnabled = true;
    await tester.pumpAndSettle();
    expect(tester.getTopRight(find.byKey(const Key('content-a'))).dx, 394);
    expect(tester.getTopRight(find.byKey(WpMultiselectList.checkKey(0))),
        const Offset(456, 0));
  });

  testWidgets('disabled: no touches, PhoneDisabledBrush check boxes',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>(selectionEnabled: true);
    addTearDown(c.dispose);
    c.setSelected('a', true);
    await tester.pumpWidget(_host(c, enabled: false));
    await tester.tap(find.byKey(const Key('content-b')), warnIfMissed: false);
    await tester.pump();
    expect(c.selected, {'a'});
    final painter = tester
        .widget<CustomPaint>(find.byKey(WpMultiselectList.checkKey(0)))
        .painter! as WpCheckBoxPainter;
    expect(painter.borderColor, const Color(0x66ffffff));
    expect(painter.glyphColor, const Color(0x66ffffff));
  });

  testWidgets('keyboard: Space is the item tap, or toggles when selecting',
      (tester) async {
    _surface(tester);
    final c = WpMultiselectController<String>();
    addTearDown(c.dispose);
    final tapped = <String>[];
    await tester.pumpWidget(_host(c, tapped: tapped));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(tapped, ['a']);
    c.setSelected('b', true);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.selected, {'a', 'b'});
  });

  testWidgets('semantics: selected state and tap', (tester) async {
    _surface(tester);
    final handle = tester.ensureSemantics();
    final c = WpMultiselectController<String>(selectionEnabled: true);
    addTearDown(c.dispose);
    c.setSelected('b', true);
    await tester.pumpWidget(_host(c));
    final node = tester.getSemantics(find.byKey(const Key('content-b')));
    final data = node.getSemanticsData();
    // ignore: deprecated_member_use
    expect(data.hasFlag(SemanticsFlag.isSelected), isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  test('controller: first select enables, last unselect disables', () {
    final c = WpMultiselectController<int>();
    c.setSelected(1, true);
    expect(c.selectionEnabled, isTrue);
    c.setSelected(2, true);
    c.setSelected(1, false);
    expect(c.selectionEnabled, isTrue);
    c.retainAll([1]);
    expect(c.selected, isEmpty);
    expect(c.selectionEnabled, isFalse);
    c.dispose();
  });
}
