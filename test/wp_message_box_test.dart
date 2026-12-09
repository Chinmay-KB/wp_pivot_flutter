// WpMessageBox / showWpMessageBox: SDK ContentDialog geometry and colours
// (8.1 view pixels × 1.2, layout-rounded; WpButton), results, keyboard and
// back, and the Toolkit CustomMessageBox motion (BackwardIn / BackwardOut
// swivels, unfaded dim).
//
// SemanticsData.hasFlag is deprecated after Flutter 3.32; its replacement
// (flagsCollection) is not in 3.22, the package minimum.
// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'dart:ui' show SemanticsAction, SemanticsFlag;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_buttons.dart';
import 'package:wp_pivot_flutter/src/wp_message_box.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_swivel_transition.dart';
import 'package:wp_pivot_flutter/src/wp_toolkit_transitions.dart';

const _ms = Duration(milliseconds: 1);
const _light = WpPhoneThemeData(
  backgroundColor: Color(0xffffffff),
  foregroundColor: Color(0xff000000),
);

void _surface(WidgetTester tester, {double width = 480}) {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _Host {
  Future<WpMessageBoxResult>? result;
}

Widget _app(
  _Host host, {
  WpPhoneThemeData theme = const WpPhoneThemeData.dark(),
  bool reduceMotion = false,
  String? title = 'delete?',
  bool primaryEnabled = true,
}) {
  return MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: WpPhoneTheme(
      data: theme,
      child: Builder(
        builder: (context) => Center(
          child: GestureDetector(
            key: const ValueKey('open'),
            behavior: HitTestBehavior.opaque,
            onTap: () => host.result = showWpMessageBox(
              context: context,
              title: title,
              content: const Text('this item will be deleted.'),
              primaryButtonText: 'delete',
              secondaryButtonText: 'cancel',
              isPrimaryButtonEnabled: primaryEnabled,
            ),
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester, _Host host) async {
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pump(); // push; t = 0
  await tester.pump(_ms * 400); // settled
}

Finder _border(Key button) => find.descendant(
    of: find.byKey(button), matching: find.byKey(WpButton.borderKey));

Color _labelColor(WidgetTester tester, String text) =>
    DefaultTextStyle.of(tester.element(find.text(text))).style.color!;

double _panelOpacity(WidgetTester tester) => tester
    .widget<Opacity>(find.descendant(
        of: find.byType(WpSwivelTransition), matching: find.byType(Opacity)))
    .opacity;

double _rotation(WidgetTester tester) {
  final m = tester
      .renderObject<WpRenderStoryboardTransform>(
          find.byKey(WpSwivelTransition.transformKey))
      .effectiveTransform;
  return math.atan2(m.entry(2, 1), m.entry(2, 2)) * 180 / math.pi;
}

void main() {
  group('layout (SDK ContentDialog, wpViewPx)', () {
    testWidgets('title, content and two half-width buttons', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);

      final panel = tester.getRect(find.byKey(WpMessageBox.panelKey));
      expect(panel.topLeft, Offset.zero);
      expect(panel.width, 480);

      // 19 and 33.5 view pixels: 22.8 and 40.2, layout-rounded.
      final title = tester.getRect(find.byKey(WpMessageBox.titleKey));
      expect(title.left, 23);
      expect(title.top, 40);

      // 16.5 view pixels: 19.8, rounded.
      final content = tester.getRect(find.byKey(WpMessageBox.contentKey));
      expect(content.left, 23);
      expect(content.top, title.bottom + 20);

      final primary = tester.getRect(_border(WpMessageBox.primaryButtonKey));
      final secondary =
          tester.getRect(_border(WpMessageBox.secondaryButtonKey));
      // The content row is its padding and text, and at least 42 tall.
      final buttonsTop = math.max(content.bottom, title.bottom + 42);
      // Host padding top 29 (24 view px), then WpButton's 11 overhang.
      expect(primary.top, closeTo(buttonsTop + 29 + 11, 1e-6));
      // WpButton: 69 minimum, less two 11 overhangs.
      expect(primary.height, 69 - 22);
      // Hosts: 23 | 11 · 11 | 23 (19 and 9.5 view px).
      expect(primary.left, 23);
      expect(primary.right, 240 - 11);
      expect(secondary.left, 240 + 11);
      expect(secondary.right, 480 - 23);
      expect(secondary.top, primary.top);
      // Host padding bottom 11 below the overhang.
      expect(panel.bottom, closeTo(primary.bottom + 11 + 11, 1e-6));

      final titleText = tester.widget<Text>(find.byKey(WpMessageBox.titleKey));
      expect(titleText.style!.fontSize, closeTo(30.6, 1e-9));
      expect(titleText.style!.fontWeight, FontWeight.w600);
      final contentStyle = DefaultTextStyle.of(
              tester.element(find.text('this item will be deleted.')))
          .style;
      expect(contentStyle.fontSize, closeTo(21.768, 1e-9));
      expect(contentStyle.fontWeight, FontWeight.w400);
      final label =
          DefaultTextStyle.of(tester.element(find.text('delete'))).style;
      expect(label.fontSize, closeTo(21.768, 1e-9));
      expect(label.fontWeight, FontWeight.w600);
    });

    testWidgets('one button keeps its half', (tester) async {
      _surface(tester);
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topCenter,
          child: WpMessageBox(title: 'title', primaryButtonText: 'ok'),
        ),
      ));
      final ok = tester.getRect(_border(WpMessageBox.primaryButtonKey));
      expect(ok.left, 23);
      expect(ok.right, 240 - 11);
      expect(find.byKey(WpMessageBox.secondaryButtonKey), findsNothing);
    });

    testWidgets('no title: the title row is its 40 margin', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, title: null));
      await _open(tester, host);
      expect(find.byKey(WpMessageBox.titleKey), findsNothing);
      final content = tester.getRect(find.byKey(WpMessageBox.contentKey));
      expect(content.top, 40 + 20);
    });

    testWidgets('a top inset is coloured but not used', (tester) async {
      _surface(tester);
      await tester.pumpWidget(const MediaQuery(
        data: MediaQueryData(
          size: Size(480, 800),
          padding: EdgeInsets.only(top: 32),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: WpMessageBox(title: 'title'),
          ),
        ),
      ));
      expect(tester.getRect(find.byKey(WpMessageBox.panelKey)).top, 0);
      expect(tester.getRect(find.byKey(WpMessageBox.titleKey)).top, 32 + 40);
    });
  });

  group('colours', () {
    Color panelColor(WidgetTester tester) =>
        tester.widget<ColoredBox>(find.byKey(WpMessageBox.panelKey)).color;
    Color dimColor(WidgetTester tester) =>
        tester.widget<ColoredBox>(find.byKey(wpMessageBoxDimKey)).color;
    Color borderColor(WidgetTester tester, Key button) =>
        ((tester.widget<DecoratedBox>(_border(button)).decoration
                    as BoxDecoration)
                .border! as Border)
            .top
            .color;

    testWidgets('dark: #1F1F1F panel, #99000000 dim', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      expect(panelColor(tester), const Color(0xff1f1f1f));
      expect(dimColor(tester), const Color(0x99000000));
      expect(borderColor(tester, WpMessageBox.primaryButtonKey),
          const Color(0xffffffff));
    });

    testWidgets('light: #DDDDDD panel, #99FFFFFF dim', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, theme: _light));
      await _open(tester, host);
      expect(panelColor(tester), const Color(0xffdddddd));
      expect(dimColor(tester), const Color(0x99ffffff));
      expect(borderColor(tester, WpMessageBox.primaryButtonKey),
          const Color(0xff000000));
    });

    testWidgets('pressed: accent fill and white text', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, theme: _light));
      await _open(tester, host);
      final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(WpMessageBox.primaryButtonKey)));
      await tester.pump(kPressTimeout);
      final box =
          tester.widget<DecoratedBox>(_border(WpMessageBox.primaryButtonKey));
      expect((box.decoration as BoxDecoration).color,
          const WpPhoneThemeData().accentColor);
      expect(_labelColor(tester, 'delete'), const Color(0xffffffff));
      await gesture.cancel();
      await tester.pump();
    });

    testWidgets('disabled: PhoneBaseLow border and text, no result',
        (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, primaryEnabled: false));
      await _open(tester, host);
      expect(borderColor(tester, WpMessageBox.primaryButtonKey),
          const Color(0x73ffffff));
      expect(_labelColor(tester, 'delete'), const Color(0x73ffffff));
      await tester.tap(find.byKey(WpMessageBox.primaryButtonKey));
      await tester.pump(_ms * 400);
      expect(find.byKey(WpMessageBox.panelKey), findsOneWidget);
    });
  });

  group('results', () {
    Future<WpMessageBoxResult> close(
        WidgetTester tester, Future<void> Function() action) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      await action();
      await tester.pump();
      await tester.pump(_ms * 300);
      expect(find.byKey(WpMessageBox.panelKey), findsNothing);
      return host.result!;
    }

    testWidgets('primary', (tester) async {
      expect(
          await close(tester,
              () => tester.tap(find.byKey(WpMessageBox.primaryButtonKey))),
          WpMessageBoxResult.primary);
    });

    testWidgets('secondary', (tester) async {
      expect(
          await close(tester,
              () => tester.tap(find.byKey(WpMessageBox.secondaryButtonKey))),
          WpMessageBoxResult.secondary);
    });

    testWidgets('back', (tester) async {
      expect(
          await close(tester, () async {
            final navigator =
                tester.state<NavigatorState>(find.byType(Navigator));
            await navigator.maybePop();
          }),
          WpMessageBoxResult.none);
    });

    testWidgets('Escape', (tester) async {
      expect(
          await close(
              tester, () => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
          WpMessageBoxResult.none);
    });

    testWidgets('a tap on the dim does nothing', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      await tester.tapAt(const Offset(240, 700));
      await tester.pump(_ms * 400);
      expect(find.byKey(WpMessageBox.panelKey), findsOneWidget);
    });

    testWidgets('Enter on a focused button activates it', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(_ms * 300);
      expect(await host.result, WpMessageBoxResult.primary);
    });
  });

  group('motion (Toolkit CustomMessageBox)', () {
    testWidgets('BackwardIn: dim at once, panel hidden 200 ms, then settles',
        (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pump(); // t = 0
      await tester.pump(); // first frame of the route animation
      expect(tester.widget<ColoredBox>(find.byKey(wpMessageBoxDimKey)).color,
          const Color(0x99000000));
      expect(_panelOpacity(tester), 0);
      await tester.pump(_ms * 100);
      expect(_panelOpacity(tester), 0);
      expect(_rotation(tester), closeTo(-37.5, 0.01));
      await tester.pump(_ms * 100); // 200
      expect(_panelOpacity(tester), 0);
      expect(_rotation(tester), closeTo(-30, 0.01));
      await tester.pump(_ms * 75); // 275
      expect(_panelOpacity(tester), 1);
      expect(
        _rotation(tester),
        closeTo(
            -30 +
                30 *
                    const SilverlightEasing.exponential(exponent: 6)
                        .transform(0.5),
            0.01),
      );
      await tester.pump(_ms * 75); // 350
      expect(_rotation(tester), closeTo(0, 1e-9));
    });

    testWidgets('BackwardOut: 250 ms swivel; the dim stays until it ends',
        (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      await tester.tap(find.byKey(WpMessageBox.secondaryButtonKey));
      await tester.pump(); // t = 0
      await tester.pump(); // reverse started
      await tester.pump(_ms * 125);
      expect(
        _rotation(tester),
        closeTo(
            60 *
                const SilverlightEasing.exponential(
                  exponent: 6,
                  mode: SilverlightEasingMode.easeIn,
                ).transform(0.5),
            0.01),
      );
      expect(_panelOpacity(tester), 1);
      await tester.pump(_ms * 110); // 235
      expect(_panelOpacity(tester), 1);
      expect(tester.widget<ColoredBox>(find.byKey(wpMessageBoxDimKey)).color,
          const Color(0x99000000));
      await tester.pump(_ms * 20); // past 250
      expect(find.byKey(wpMessageBoxDimKey), findsNothing);
      expect(await host.result, WpMessageBoxResult.secondary);
    });

    testWidgets('reduced motion: shown flat at once', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, reduceMotion: true));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pump();
      await tester.pump(_ms * 10);
      expect(_panelOpacity(tester), 1);
      expect(
          tester
              .renderObject<WpRenderStoryboardTransform>(
                  find.byKey(WpSwivelTransition.transformKey))
              .effectiveTransform,
          Matrix4.identity());
    });
  });

  testWidgets('semantics: the route is named by the title; buttons',
      (tester) async {
    _surface(tester);
    final handle = tester.ensureSemantics();
    final host = _Host();
    await tester.pumpWidget(_app(host, primaryEnabled: false));
    await _open(tester, host);
    final cancel = tester
        .getSemantics(find.byKey(WpMessageBox.secondaryButtonKey))
        .getSemanticsData();
    expect(cancel.label, 'cancel');
    expect(cancel.hasFlag(SemanticsFlag.isButton), isTrue);
    expect(cancel.hasFlag(SemanticsFlag.isEnabled), isTrue);
    expect(cancel.hasAction(SemanticsAction.tap), isTrue);
    final delete = tester
        .getSemantics(find.byKey(WpMessageBox.primaryButtonKey))
        .getSemanticsData();
    expect(delete.label, 'delete');
    expect(delete.hasFlag(SemanticsFlag.hasEnabledState), isTrue);
    expect(delete.hasFlag(SemanticsFlag.isEnabled), isFalse);
    expect(delete.hasAction(SemanticsAction.tap), isFalse);
    expect(find.bySemanticsLabel('delete?'), findsWidgets);
    handle.dispose();
  });
}
