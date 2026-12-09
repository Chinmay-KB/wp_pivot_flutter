import 'dart:ui' show SemanticsAction, SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

Widget _scene(
  Widget child, {
  WpPhoneThemeData theme = const WpPhoneThemeData.dark(),
}) {
  return MaterialApp(
    home: WpPhoneTheme(
      data: theme,
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        body: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );
}

List<String> get _alphabet => List<String>.generate(
      26,
      (index) => String.fromCharCode('a'.codeUnitAt(0) + index),
    );

void main() {
  testWidgets('grid reproduces measured 480-unit geometry', (tester) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: _alphabet,
            enabledLetters: _alphabet.toSet(),
            onSelected: (_) {},
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(WpAlphabetGrid)), const Size(480, 784));
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-a'))),
      const Rect.fromLTWH(24, 19, 99, 99),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-b'))),
      const Rect.fromLTWH(135, 19, 99, 99),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-d'))),
      const Rect.fromLTWH(357, 19, 99, 99),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-e'))),
      const Rect.fromLTWH(24, 130, 99, 99),
    );
  });

  testWidgets('grid scales cells, margins, and gutters proportionally',
      (tester) async {
    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 240,
          child: WpAlphabetGrid(
            letters: const <String>['a', 'b', 'c', 'd', 'e'],
            enabledLetters: const <String>{'a', 'b', 'c', 'd', 'e'},
            onSelected: (_) {},
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(WpAlphabetGrid)), const Size(240, 114.5));
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-a'))),
      const Rect.fromLTWH(12, 9.5, 49.5, 49.5),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-b'))),
      const Rect.fromLTWH(67.5, 9.5, 49.5, 49.5),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-e'))),
      const Rect.fromLTWH(12, 65, 49.5, 49.5),
    );
  });

  testWidgets(
      'enabled cells select and disabled cells expose disabled semantics',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final selected = <String>[];
    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: const <String>['a', 'b'],
            enabledLetters: const <String>{'b'},
            onSelected: selected.add,
          ),
        ),
      ),
    );

    final disabled =
        tester.getSemantics(find.bySemanticsLabel('a')).getSemanticsData();
    final enabled =
        tester.getSemantics(find.bySemanticsLabel('b')).getSemanticsData();
    // ignore: deprecated_member_use
    expect(disabled.hasFlag(SemanticsFlag.isEnabled), isFalse);
    expect(disabled.hasAction(SemanticsAction.tap), isFalse);
    // ignore: deprecated_member_use
    expect(enabled.hasFlag(SemanticsFlag.isEnabled), isTrue);
    expect(enabled.hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(find.bySemanticsLabel('a'));
    await tester.tap(find.bySemanticsLabel('b'));
    expect(selected, const <String>['b']);
    semantics.dispose();
  });

  testWidgets('keyboard selects enabled cells and Escape cancels',
      (tester) async {
    final selected = <String>[];
    var cancels = 0;
    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: const <String>['a', 'b'],
            enabledLetters: const <String>{'b'},
            onSelected: selected.add,
            onCancel: () => cancels++,
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(selected, const <String>['b']);
    expect(cancels, 1);
  });

  testWidgets('background tap and dismiss semantics cancel without selection',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var cancels = 0;
    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: const <String>['a'],
            enabledLetters: const <String>{'a'},
            onSelected: (_) {},
            onCancel: () => cancels++,
          ),
        ),
      ),
    );

    final grid = find.bySemanticsLabel('Alphabet jump list');
    expect(
      tester.getSemantics(grid).getSemanticsData().hasAction(
            SemanticsAction.dismiss,
          ),
      isTrue,
    );
    await tester.tapAt(const Offset(10, 10));
    expect(cancels, 1);
    semantics.dispose();
  });

  testWidgets('theme colors and custom cell contents are reusable',
      (tester) async {
    const theme = WpPhoneThemeData.dark(
      accentColor: Color(0xff112233),
      disabledColor: Color(0xff334455),
    );
    await tester.pumpWidget(
      _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: const <String>['a', 'b'],
            enabledLetters: const <String>{'a'},
            onSelected: (_) {},
            cellBuilder: (context, letter, enabled) => Text(
              '$letter:${enabled ? 'on' : 'off'}',
            ),
          ),
        ),
        theme: theme,
      ),
    );

    expect(find.text('a:on'), findsOneWidget);
    expect(find.text('b:off'), findsOneWidget);
    final enabledMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('wp-alphabet-cell-a')),
            matching: find.byType(Material),
          )
          .first,
    );
    final disabledMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('wp-alphabet-cell-b')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(enabledMaterial.color, theme.accentColor);
    expect(disabledMaterial.color, theme.disabledColor);
  });

  group('animated open and close', () {
    Widget host({
      required bool open,
      List<String>? log,
      List<String>? selected,
      Color? backdrop,
    }) {
      return _scene(
        SizedBox(
          width: 480,
          child: WpAlphabetGrid(
            letters: _alphabet,
            enabledLetters: _alphabet.toSet(),
            onSelected: (letter) => selected?.add(letter),
            animated: true,
            open: open,
            rowBackdropColor: backdrop,
            onOpened: () => log?.add('opened'),
            onClosed: () => log?.add('closed'),
          ),
        ),
      );
    }

    // Projected height of a row's first cell, as a fraction of its rest
    // height; 0 when the row is hidden edge-on.
    double rowScaleY(WidgetTester tester, int row) {
      final hidden = find.descendant(
        of: find.byKey(ValueKey('wp-alphabet-row-$row')),
        matching: find.byType(Visibility),
      );
      if (hidden.evaluate().isNotEmpty) return 0;
      final cell =
          find.byKey(ValueKey('wp-alphabet-cell-${_alphabet[row * 4]}'));
      return (tester.getBottomLeft(cell).dy - tester.getTopLeft(cell).dy) / 99;
    }

    testWidgets('rows swivel in top to bottom, then report opened',
        (tester) async {
      final log = <String>[];
      await tester.pumpWidget(host(open: true, log: log));
      for (var row = 0; row < 7; row++) {
        expect(rowScaleY(tester, row), 0, reason: 'row $row edge-on at 0');
      }

      final total = WpAlphabetGridMotion.openTotal(7);
      await tester.pump(WpAlphabetGridMotion.openStagger * 2 +
          WpAlphabetGridMotion.openDuration * 0.5);
      final heights = [for (var r = 0; r < 7; r++) rowScaleY(tester, r)];
      for (var r = 1; r < 7; r++) {
        expect(heights[r], lessThanOrEqualTo(heights[r - 1]),
            reason: 'row $r opens after row ${r - 1}: $heights');
      }
      expect(heights.first, greaterThan(0));
      expect(log, isEmpty);

      await tester.pump(total);
      await tester.pump();
      expect(log, <String>['opened']);
      for (var row = 0; row < 7; row++) {
        expect(rowScaleY(tester, row), 1);
      }
      expect(
        tester.getRect(find.byKey(const ValueKey('wp-alphabet-cell-a'))),
        const Rect.fromLTWH(24, 19, 99, 99),
      );
    });

    testWidgets('open swivels the top edge away, close toward the viewer',
        (tester) async {
      expect(
        WpAlphabetGridMotion.openAngle(0, Duration.zero),
        WpAlphabetGridMotion.edgeOnDegrees,
      );
      expect(WpAlphabetGridMotion.openAngle(0, const Duration(seconds: 1)), 0);
      expect(WpAlphabetGridMotion.closeAngle(0, Duration.zero), 0);
      expect(
        WpAlphabetGridMotion.closeAngle(0, const Duration(seconds: 1)),
        -WpAlphabetGridMotion.edgeOnDegrees,
      );
      // Mid-open, the top edge of row 0 is drawn narrower than its bottom.
      await tester.pumpWidget(host(open: true));
      await tester.pump(WpAlphabetGridMotion.openDuration * 0.5);
      final m = tester
          .widget<Transform>(find
              .descendant(
                of: find.byKey(const ValueKey('wp-alphabet-row-0')),
                matching: find.byType(Transform),
              )
              .first)
          .transform;
      double wAt(double y) => m.entry(3, 1) * y + m.entry(3, 3);
      expect(wAt(19), greaterThan(wAt(118)), reason: 'top farther (w > 1)');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('closing ignores input and reports closed after the cascade',
        (tester) async {
      final log = <String>[];
      final selected = <String>[];
      await tester.pumpWidget(host(open: true, log: log, selected: selected));
      await tester.pump(const Duration(seconds: 1));
      expect(log, <String>['opened']);

      await tester.pumpWidget(host(open: false, log: log, selected: selected));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.tapAt(const Offset(240, 400));
      expect(selected, isEmpty);

      await tester.pump(WpAlphabetGridMotion.closeTotal(7));
      await tester.pump();
      expect(log, <String>['opened', 'closed']);
      for (var row = 0; row < 7; row++) {
        expect(rowScaleY(tester, row), 0);
      }
      await tester.tapAt(const Offset(73, 68));
      expect(selected, isEmpty);
    });

    testWidgets('each row carries its own backdrop band', (tester) async {
      await tester.pumpWidget(host(
        open: true,
        backdrop: WpAlphabetGridGeometry.rowBackdropColor,
      ));
      await tester.pump(const Duration(seconds: 1));
      final bands = find.byWidgetPredicate((w) =>
          w is ColoredBox &&
          w.color == WpAlphabetGridGeometry.rowBackdropColor);
      expect(bands, findsNWidgets(7));
      expect(tester.getRect(bands.at(0)), const Rect.fromLTWH(0, 0, 480, 124));
      expect(
        tester.getRect(bands.at(1)),
        const Rect.fromLTWH(0, 124, 480, 111),
      );
      expect(
        tester.getRect(bands.at(6)),
        const Rect.fromLTWH(0, 679, 480, 105),
      );
    });

    testWidgets('without animated, open and close are immediate',
        (tester) async {
      final log = <String>[];
      Widget plain(bool open) => _scene(SizedBox(
            width: 480,
            child: WpAlphabetGrid(
              letters: _alphabet,
              enabledLetters: _alphabet.toSet(),
              onSelected: (_) {},
              open: open,
              onOpened: () => log.add('opened'),
              onClosed: () => log.add('closed'),
            ),
          ));
      await tester.pumpWidget(plain(true));
      await tester.pump();
      expect(log, <String>['opened']);
      expect(
        find.descendant(
          of: find.byType(WpAlphabetGrid),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
      await tester.pumpWidget(plain(false));
      await tester.pump();
      expect(log, <String>['opened', 'closed']);
    });
  });
}
