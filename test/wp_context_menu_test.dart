// WpContextMenu: placement, interaction, and a numeric golden of the open
// motion, the item layout and the page zoom (repo convention #88: canonical
// JSON, 4 decimals).
//
//   flutter test test/wp_context_menu_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_app_list.dart';
import 'package:wp_pivot_flutter/src/wp_context_menu.dart';

const _golden = 'test/goldens/wp_context_menu.json';
const _ms = Duration(milliseconds: 1);
const _labels = ['pin to start', 'rate and review', 'uninstall'];

class _Log {
  final events = <String>[];
}

Widget _app(_Log log, {int rows = 10}) => MaterialApp(
      home: WpContextMenuArea(
        child: ListView(
          padding: const EdgeInsets.only(top: 51),
          children: [
            for (var r = 0; r < rows; r++)
              WpContextMenu(
                key: ValueKey('owner-$r'),
                onOpened: () => log.events.add('opened $r'),
                onClosed: () => log.events.add('closed $r'),
                items: [
                  for (final label in _labels)
                    WpContextMenuItem(
                        text: label, onTap: () => log.events.add('$label $r')),
                ],
                child: WpAppListRow(
                  icon: const SizedBox(),
                  label: 'app $r',
                  onTap: () => log.events.add('launch $r'),
                ),
              ),
          ],
        ),
      ),
    );

Future<TestGesture> _hold(WidgetTester tester, int row) async {
  final gesture = await tester
      .startGesture(tester.getCenter(find.byKey(ValueKey('owner-$row'))));
  await tester.pump(kLongPressTimeout + _ms); // the hold fires
  await tester.pump(); // the frame after it opens the menu: t = 0
  return gesture;
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(480, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

bool _menuShown() => find.byKey(WpContextMenu.menuKey).evaluate().isNotEmpty;

Object? _canonical(Object? v) {
  if (v is double) return double.parse(v.toStringAsFixed(4)) + 0.0;
  if (v is int) return v.toDouble();
  if (v is List) return v.map(_canonical).toList();
  if (v is Map) {
    return {for (final e in v.entries) e.key as String: _canonical(e.value)};
  }
  return v;
}

List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height];

Map<String, Object?> _describe(WidgetTester tester) {
  final page =
      tester.widget<Transform>(find.byKey(WpContextMenu.pageKey)).transform;
  // toARGB32 / .a, the replacements, are newer than Flutter 3.22.
  final dim = tester
      .widget<ColoredBox>(find.byKey(WpContextMenu.dimKey))
      .color
      // ignore: deprecated_member_use
      .alpha;
  final out = <String, Object?>{
    'page_scale': page.storage[0],
    'dim_alpha': dim,
    'owner': _rect(tester.getRect(find.byKey(WpContextMenu.ownerKey))),
  };
  if (_menuShown()) {
    out['menu'] = _rect(tester.getRect(find.byKey(WpContextMenu.menuKey)));
    out['panel'] = _rect(tester.getRect(find.byKey(WpContextMenu.panelKey)));
    for (final (name, key) in [
      ('line_top', WpContextMenu.topLineKey),
      ('line_bottom', WpContextMenu.bottomLineKey),
    ]) {
      out[name] = {
        'rect': _rect(tester.getRect(find.byKey(key))),
        'opacity': tester.widget<Opacity>(find.byKey(key)).opacity,
      };
    }
    out['items'] = [
      for (var i = 0; i < _labels.length; i++)
        _rect(tester.getRect(find.byKey(WpContextMenu.itemKey(i)))),
    ];
  }
  return out;
}

void main() {
  group('placement (TK AdjustContextMenuPositionForPortraitMode)', () {
    const bounds = Rect.fromLTWH(0, 0, 480, 800);
    test('below the owner when it fits', () {
      final p = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 100, 480, 74),
          touchY: 130,
          menuHeight: 200);
      expect((p.top, p.reversed), (174, false));
    });
    test('above the owner, reversed, when only that fits', () {
      final p = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 650, 480, 74),
          touchY: 680,
          menuHeight: 200);
      expect((p.top, p.reversed), (450, true));
    });
    test('at the touch point when neither side fits', () {
      final p = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 100, 480, 600),
          touchY: 300,
          menuHeight: 200);
      expect((p.top, p.reversed), (300, false));
      final q = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 100, 480, 600),
          touchY: 700,
          menuHeight: 200);
      expect((q.top, q.reversed), (500, true));
    });
    test('bottom-aligned, then top-aligned when taller than the bounds', () {
      final p = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 100, 480, 600),
          touchY: null,
          menuHeight: 200);
      expect((p.top, p.reversed), (600, true));
      final q = wpContextMenuPlacement(
          bounds: bounds,
          owner: const Rect.fromLTWH(0, 0, 480, 74),
          touchY: 30,
          menuHeight: 900);
      expect((q.top, q.reversed), (0, false));
    });
  });

  testWidgets('a tap launches the row and opens nothing', (tester) async {
    _surface(tester);
    final log = _Log();
    await tester.pumpWidget(_app(log));
    await tester.tap(find.byKey(const ValueKey('owner-1')));
    await tester.pumpAndSettle();
    expect(log.events, ['launch 1']);
    expect(_menuShown(), isFalse);
  });

  testWidgets('a hold opens the menu over the receded page, without a launch',
      (tester) async {
    _surface(tester);
    final log = _Log();
    await tester.pumpWidget(_app(log));
    final ownerRect = tester.getRect(find.byKey(const ValueKey('owner-1')));
    final gesture = await _hold(tester, 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(log.events, ['opened 1']);
    expect(_menuShown(), isTrue);
    for (final label in _labels) {
      expect(find.text(label), findsOneWidget);
    }
    // The live owner is hidden; its snapshot sits at the owner's unscaled rect.
    final owner = tester.widget<Opacity>(find
        .ancestor(of: find.byType(WpAppListRow), matching: find.byType(Opacity))
        .at(1)); // index 0 is row 0's
    expect(owner.opacity, 0);
    expect(tester.getRect(find.byKey(WpContextMenu.ownerKey)), ownerRect);
    // Full width, directly below the row's hold target: NATIVE, 5 below the
    // row's top and 73 tall (#176), so 4 below the 74-pixel slot.
    final menu = tester.getRect(find.byKey(WpContextMenu.menuKey));
    final ownerBottom = ownerRect.top + 5 + 73;
    expect((menu.left, menu.width, menu.top), (0, 480, ownerBottom));
    // NATIVE: 2 + 2 line pixels, 18 padding, 64 per item, 26 padding.
    expect(menu.height, 8 + 18 + 3 * 64 + 26);
    expect(tester.getRect(find.byKey(WpContextMenu.itemKey(0))),
        Rect.fromLTWH(0, ownerBottom + 4 + 18, 480, 64));
    // Dark theme: a white panel and black text.
    final panel = tester.widget<Container>(find.byKey(WpContextMenu.panelKey));
    expect(panel.color, const Color(0xffffffff));
    final text = tester.widget<Text>(find.text('pin to start'));
    expect(text.style!.color, const Color(0xff000000));
    expect(text.style!.fontSize, WpContextMenuGeometry.fontSize);
    expect(tester.getTopLeft(find.text('pin to start')).dx, 25);
  });

  testWidgets(
      'tapping outside closes: the menu goes at once, the page returns over 0.3 s',
      (tester) async {
    _surface(tester);
    final log = _Log();
    await tester.pumpWidget(_app(log));
    await (await _hold(tester, 1)).up();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(240, 780));
    await tester.pump();
    expect(_menuShown(), isFalse);
    expect(find.byKey(WpContextMenu.ownerKey), findsOneWidget,
        reason: 'still returning');
    await tester.pump(WpContextMenuMotion.backgroundReturn ~/ 2);
    final scale = tester
        .widget<Transform>(find.byKey(WpContextMenu.pageKey))
        .transform
        .storage[0];
    expect(scale, inExclusiveRange(WpContextMenuMotion.backgroundScale, 1));
    await tester.pump(WpContextMenuMotion.backgroundReturn ~/ 2 + _ms);
    expect(find.byKey(WpContextMenu.ownerKey), findsNothing);
    expect(log.events, ['opened 1', 'closed 1']);
    expect(
        tester
            .widget<Transform>(find.byKey(WpContextMenu.pageKey))
            .transform
            .storage[0],
        1);
    final owner = tester.widget<Opacity>(find
        .ancestor(of: find.byType(WpAppListRow), matching: find.byType(Opacity))
        .at(1));
    expect(owner.opacity, 1, reason: 'the live owner is shown again');
  });

  testWidgets('an item closes the menu, then runs', (tester) async {
    _surface(tester);
    final log = _Log();
    await tester.pumpWidget(_app(log));
    await (await _hold(tester, 2)).up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('uninstall'));
    await tester.pump();
    expect(_menuShown(), isFalse);
    expect(log.events, ['opened 2', 'uninstall 2']);
    await tester.pumpAndSettle();
    expect(log.events, ['opened 2', 'uninstall 2', 'closed 2']);
  });

  testWidgets('a disabled item does nothing', (tester) async {
    _surface(tester);
    await tester.pumpWidget(const MaterialApp(
      home: WpContextMenuArea(
        child: Center(
          child: WpContextMenu(
            items: [WpContextMenuItem(text: 'uninstall')],
            child: SizedBox(
                width: 480,
                height: 74,
                child: ColoredBox(color: Color(0xff3e65ff))),
          ),
        ),
      ),
    ));
    final gesture = await tester.startGesture(const Offset(240, 400));
    await tester.pump(kLongPressTimeout + _ms);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('uninstall'));
    await tester.pump();
    expect(_menuShown(), isTrue);
    final text = tester.widget<Text>(find.text('uninstall'));
    // ignore: deprecated_member_use
    expect(text.style!.color!.alpha, 128, reason: 'TK: 0.5 opacity');
  });

  testWidgets('a child that is not a WpContextMenuOwner is its own owner',
      (tester) async {
    _surface(tester);
    await tester.pumpWidget(MaterialApp(
      home: WpContextMenuArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 100),
            child: WpContextMenu(
              key: const ValueKey('owner-plain'),
              items: [WpContextMenuItem(text: 'pin to start', onTap: () {})],
              child: const ColoredBox(
                color: Color(0xff202020),
                child: SizedBox(width: 480, height: 74),
              ),
            ),
          ),
        ),
      ),
    ));
    final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('owner-plain'))));
    await tester.pump(kLongPressTimeout + _ms);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(WpContextMenu.menuKey)).top, 174);
  });

  test('WpAppListRow reports the native hold target at any scale', () {
    const row = WpAppListRow(icon: SizedBox(), label: 'app');
    expect(row.contextMenuOwnerRect(const Size(480, 74)),
        const Rect.fromLTWH(0, 5, 480, 73));
    // In a WpAppListView the row can be narrower than its scale implies.
    expect(row.contextMenuOwnerRect(const Size(200, 37)),
        const Rect.fromLTWH(0, 2.5, 200, 36.5));
  });

  testWidgets('back closes the menu instead of popping', (tester) async {
    _surface(tester);
    final log = _Log();
    await tester.pumpWidget(_app(log));
    await (await _hold(tester, 1)).up();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(_menuShown(), isFalse);
    await tester.pumpAndSettle();
    expect(log.events, ['opened 1', 'closed 1']);
    expect(find.byType(WpContextMenuArea), findsOneWidget,
        reason: 'the route did not pop');
  });

  testWidgets('the open motion, layout and zoom are as recorded',
      (tester) async {
    _surface(tester);
    const times = [0, 100, 200, 299, 301, 350, 400, 479, 480, 600];
    final actual = <String, Object?>{};
    for (final (name, row) in [('below', 1), ('reversed', 9)]) {
      await tester.pumpWidget(_app(_Log(), rows: 10));
      await tester.pumpWidget(_app(_Log(), rows: 10)); // settle the list
      if (row == 9) {
        await tester.scrollUntilVisible(
            find.byKey(const ValueKey('owner-9')), 100);
        await tester.pumpAndSettle();
      }
      final gesture = await _hold(tester, row);
      var elapsed = 0;
      for (final ms in times) {
        await tester.pump(Duration(milliseconds: ms - elapsed));
        elapsed = ms;
        actual['$name.t$ms'] = _canonical(_describe(tester));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text(_labels.first));
      actual['$name.text'] = _canonical({
        'font_size': text.style!.fontSize,
        'weight': text.style!.fontWeight!.value,
      });
      await tester.tapAt(const Offset(240, 5));
      await tester.pumpAndSettle();
    }
    final file = File(_golden);
    if (autoUpdateGoldenFiles) {
      file
        ..createSync(recursive: true)
        ..writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(actual)}\n');
      return;
    }
    expect(file.existsSync(), isTrue, reason: 'Record with --update-goldens.');
    final expected =
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    for (final key in {...expected.keys, ...actual.keys}) {
      expect(actual[key], _canonical(expected[key]), reason: key);
    }
  });
}
