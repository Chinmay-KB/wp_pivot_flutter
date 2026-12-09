// WpMessageBox / showWpMessageBox: SDK ContentDialog geometry and colours
// (8.1 view pixels × 1.2), results, keyboard and back, and the Toolkit
// CustomMessageBox motion (BackwardIn / BackwardOut swivels, unfaded dim).
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_message_box.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_swivel_transition.dart';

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

double _panelOpacity(WidgetTester tester) => tester
    .widget<Opacity>(find.descendant(
        of: find.byType(WpSwivelTransition), matching: find.byType(Opacity)))
    .opacity;

double _rotation(WidgetTester tester) {
  final m = tester
      .widget<Transform>(find.byKey(WpSwivelTransition.transformKey))
      .transform;
  return math.atan2(m.entry(2, 1), m.entry(1, 1)) * 180 / math.pi;
}

void main() {
  group('layout (SDK ContentDialog × 1.2)', () {
    testWidgets('title, content and two half-width buttons', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);

      final panel = tester.getRect(find.byKey(WpMessageBox.panelKey));
      expect(panel.topLeft, Offset.zero);
      expect(panel.width, 480);

      final title = tester.getRect(find.byKey(WpMessageBox.titleKey));
      expect(title.left, closeTo(22.8, 1e-6));
      expect(title.top, closeTo(40.2, 1e-6));

      final content = tester.getRect(find.byKey(WpMessageBox.contentKey));
      expect(content.left, closeTo(22.8, 1e-6));
      expect(content.top, closeTo(title.bottom + 19.8, 1e-6));

      final primary = tester.getRect(
          find.byKey(WpMessageBox.buttonBorderKey(WpMessageBoxResult.primary)));
      final secondary = tester.getRect(find
          .byKey(WpMessageBox.buttonBorderKey(WpMessageBoxResult.secondary)));
      // The content row is its padding and text, and at least 42 tall.
      final buttonsTop = math.max(content.bottom, title.bottom + 42);
      // Host padding top 28.8, then the 11.4 touch overhang.
      expect(primary.top, closeTo(buttonsTop + 28.8 + 11.4, 1e-6));
      // PhoneButtonMinHeight 69 minus two 11.4 overhangs.
      expect(primary.height, closeTo(69 - 22.8, 1e-6));
      expect(primary.left, closeTo(22.8, 1e-6));
      expect(primary.right, closeTo(240 - 11.4, 1e-6));
      expect(secondary.left, closeTo(240 + 11.4, 1e-6));
      expect(secondary.right, closeTo(480 - 22.8, 1e-6));
      expect(secondary.top, primary.top);
      // Host padding bottom 11.4 below the overhang.
      expect(panel.bottom, closeTo(primary.bottom + 11.4 + 11.4, 1e-6));

      final titleText = tester.widget<Text>(find.byKey(WpMessageBox.titleKey));
      expect(titleText.style!.fontSize, closeTo(30.6, 1e-9));
      expect(titleText.style!.fontWeight, FontWeight.w600);
      final contentStyle = DefaultTextStyle.of(
              tester.element(find.text('this item will be deleted.')))
          .style;
      expect(contentStyle.fontSize, closeTo(21.768, 1e-9));
      expect(contentStyle.fontWeight, FontWeight.w400);
      final label = tester.widget<Text>(find.text('delete'));
      expect(label.style!.fontSize, closeTo(21.768, 1e-9));
      expect(label.style!.fontWeight, FontWeight.w600);
    });

    testWidgets('no title: the title row is its 40.2 margin', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, title: null));
      await _open(tester, host);
      expect(find.byKey(WpMessageBox.titleKey), findsNothing);
      final content = tester.getRect(find.byKey(WpMessageBox.contentKey));
      expect(content.top, closeTo(40.2 + 19.8, 1e-6));
    });

    testWidgets('geometry scales with the width', (tester) async {
      _surface(tester, width: 720);
      final host = _Host();
      await tester.pumpWidget(_app(host));
      await _open(tester, host);
      final title = tester.getRect(find.byKey(WpMessageBox.titleKey));
      expect(title.left, closeTo(22.8 * 1.5, 1e-6));
      expect(title.top, closeTo(40.2 * 1.5, 1e-6));
      final primary = tester.getRect(
          find.byKey(WpMessageBox.buttonBorderKey(WpMessageBoxResult.primary)));
      expect(primary.height, closeTo((69 - 22.8) * 1.5, 1e-6));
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
      expect(tester.getRect(find.byKey(WpMessageBox.titleKey)).top,
          closeTo(32 + 40.2, 1e-6));
    });
  });

  group('colours', () {
    Color panelColor(WidgetTester tester) =>
        tester.widget<ColoredBox>(find.byKey(WpMessageBox.panelKey)).color;
    Color dimColor(WidgetTester tester) =>
        tester.widget<ColoredBox>(find.byKey(wpMessageBoxDimKey)).color;
    Color borderColor(WidgetTester tester, WpMessageBoxResult which) => ((tester
                .widget<DecoratedBox>(
                    find.byKey(WpMessageBox.buttonBorderKey(which)))
                .decoration as BoxDecoration)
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
      expect(borderColor(tester, WpMessageBoxResult.primary),
          const Color(0xffffffff));
    });

    testWidgets('light: #DDDDDD panel, #99FFFFFF dim', (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, theme: _light));
      await _open(tester, host);
      expect(panelColor(tester), const Color(0xffdddddd));
      expect(dimColor(tester), const Color(0x99ffffff));
      expect(borderColor(tester, WpMessageBoxResult.primary),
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
      final box = tester.widget<DecoratedBox>(
          find.byKey(WpMessageBox.buttonBorderKey(WpMessageBoxResult.primary)));
      expect((box.decoration as BoxDecoration).color,
          const WpPhoneThemeData().accentColor);
      expect(tester.widget<Text>(find.text('delete')).style!.color,
          const Color(0xffffffff));
      await gesture.cancel();
      await tester.pump();
    });

    testWidgets('disabled: PhoneBaseLow border and text, no result',
        (tester) async {
      _surface(tester);
      final host = _Host();
      await tester.pumpWidget(_app(host, primaryEnabled: false));
      await _open(tester, host);
      expect(borderColor(tester, WpMessageBoxResult.primary),
          const Color(0x73ffffff));
      expect(tester.widget<Text>(find.text('delete')).style!.color,
          const Color(0x73ffffff));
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
              .widget<Transform>(find.byKey(WpSwivelTransition.transformKey))
              .transform,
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
    expect(
      tester.getSemantics(find.byKey(WpMessageBox.secondaryButtonKey)),
      matchesSemantics(
        label: 'cancel',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.byKey(WpMessageBox.primaryButtonKey)),
      matchesSemantics(
        label: 'delete',
        isButton: true,
        hasEnabledState: true,
      ),
    );
    expect(find.bySemanticsLabel('delete?'), findsWidgets);
    handle.dispose();
  });
}
