import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:example/component_gallery_shell.dart';
import 'package:example/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart';

Widget _gallery({bool disableAnimations = false}) {
  return ComponentGallery(disableAnimations: disableAnimations);
}

void _phoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(480, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Duration _homeToAppBarDuration(int outgoingMaxIndex) {
  final timing = WpTurnstileFeatherTiming(
    outgoingMaxIndex: outgoingMaxIndex,
    incomingMaxIndex: WpTurnstileFeather.detailPageMaxIndex,
  );
  return timing.routeDuration();
}

/// Title panel (0, 1) plus one index per scrolling layer on screen.
int _visibleHomeFeatherMax(WidgetTester tester) {
  final screen = Offset.zero & tester.view.physicalSize;
  var visible = 0;
  for (final element in find.byType(WpPhoneAutoFeather).evaluate()) {
    final box = element.renderObject! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (screen.overlaps(rect)) visible++;
  }
  return 1 + visible;
}

Finder _hardwareBackIn(Type demoType) {
  return find.descendant(
    of: find.byType(demoType),
    matching: find.byKey(const ValueKey('wp-preview-hardware-back')),
  );
}

Future<void> _tapGalleryEntry(WidgetTester tester, String title) async {
  final tapKey = switch (title) {
    'application bar' => const ValueKey('wp-phone-entry-tap-3'),
    'panorama' => const ValueKey('wp-phone-entry-tap-4'),
    'toggle switch' => const ValueKey('wp-phone-entry-tap-5'),
    'slider' => const ValueKey('wp-phone-entry-tap-6'),
    'progress bar' => const ValueKey('wp-phone-entry-tap-7'),
    'tilt effect' => const ValueKey('wp-phone-entry-tap-8'),
    _ => throw ArgumentError('Unknown gallery entry: $title'),
  };
  var finder = find.byKey(tapKey);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    finder = find.byKey(tapKey);
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  final origin = tester.getTopLeft(finder);
  await tester.tapAt(origin + const Offset(8, 8));
  await tester.pump();
}

void main() {
  testWidgets('gallery home has no Material chevron or AppBar chrome',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.bySemanticsLabel('Hardware back'), findsNothing);
    expect(find.text('components'), findsOneWidget);
  });

  for (final entry in <String, Type>{
    'slider': SliderDemo,
    'progress bar': ProgressBarDemo,
    'tilt effect': TiltEffectDemo,
  }.entries) {
    testWidgets('${entry.key} demo is discoverable and opens', (tester) async {
      _phoneViewport(tester);
      await tester.pumpWidget(_gallery(disableAnimations: true));
      await _tapGalleryEntry(tester, entry.key);
      await tester.pumpAndSettle();
      expect(find.byType(entry.value), findsOneWidget);
    });
  }

  for (final title in const <String>[
    'buttons',
    'text input',
    'auto suggest',
    'date and time pickers',
    'list picker',
    'expander and multiselect',
    'progress ring',
    'message box',
    'page transitions',
    'lockable pivot',
    'theme',
  ]) {
    for (final phone in const [false, true]) {
      testWidgets(
          '$title demo is listed and opens cleanly'
          '${phone ? ' on a 411 dp phone' : ''}', (tester) async {
        if (phone) {
          tester.view.physicalSize = const Size(720, 1560);
          tester.view.devicePixelRatio = 1.75;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        } else {
          _phoneViewport(tester);
        }
        await tester.pumpWidget(_gallery(disableAnimations: true));
        await tester.scrollUntilVisible(
          find.text(title),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text(title));
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        final navigator =
            tester.state<NavigatorState>(find.byType(Navigator).first);
        expect(navigator.canPop(), isTrue);
      });
    }
  }

  testWidgets('title panel and body text follow the WP8 page template',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery(disableAnimations: true));
    await tester.pumpAndSettle();
    // TitlePanel 12 + PhoneHorizontalMargin 12; PageTitle margin 9.
    expect(tester.getTopLeft(find.text('windows phone')).dx, 24);
    expect(tester.getTopLeft(find.text('components')).dx, 21);
    expect(
        tester.getTopLeft(find.textContaining('Experimental Flutter')).dx, 24);
  });

  testWidgets('a 411 dp phone shows the 480 layout scaled to fit',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 1.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_gallery(disableAnimations: true));
    await tester.pumpAndSettle();
    const scale = (720 / 1.75) / 480;
    expect(tester.getTopLeft(find.text('windows phone')).dx,
        moreOrLessEquals(24 * scale, epsilon: 0.01));
    // Laid out at 480 reference pixels, painted at the scale.
    final title = find.text('windows phone');
    expect(tester.getRect(title).width / tester.getSize(title).width,
        moreOrLessEquals(scale, epsilon: 0.001));
  });

  testWidgets('gallery pages stay inside the system safe area', (tester) async {
    _phoneViewport(tester);
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(_gallery(disableAnimations: true));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('windows phone')).dy,
        greaterThanOrEqualTo(40));
    await tester.scrollUntilVisible(
      find.text('lockable pivot'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('lockable pivot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lockable pivot'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('MAIL')).dy, greaterThanOrEqualTo(40));
  });

  testWidgets('rows scrolled into view feather out, top row first',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await tester.scrollUntilVisible(
      find.text('theme'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // On-screen rows, top to bottom.
    final screen = Offset.zero & tester.view.physicalSize;
    final rows = find.byType(WpPhoneAutoFeather).evaluate().where((e) {
      final box = e.renderObject! as RenderBox;
      return screen.overlaps(box.localToGlobal(Offset.zero) & box.size);
    }).toList()
      ..sort((a, b) => (a.renderObject! as RenderBox)
          .localToGlobal(Offset.zero)
          .dy
          .compareTo(
              (b.renderObject! as RenderBox).localToGlobal(Offset.zero).dy));
    expect(rows.length, greaterThan(2));
    Matrix4 transformOf(Element row) => tester
        .widget<Transform>(find
            .descendant(
                of: find.byWidget(row.widget), matching: find.byType(Transform))
            .first)
        .transform;

    // The feather Transform at rest: perspective only, no rotation.
    final rest = Matrix4.identity()..setEntry(3, 2, 0.001);
    bool atRest(Element row) => transformOf(row) == rest;
    expect(rows.every(atRest), isTrue);

    await tester.tap(find.text('theme'));
    await tester.pump();
    // The top on-screen row takes index 2 and starts after 2 x 50 ms; the
    // bottom row is ranked last and is still waiting for its stagger.
    const step = WpTurnstileFeather.forwardOutDelayMs;
    await tester.pump(const Duration(milliseconds: 2 * step + 20));
    expect(atRest(rows.first), isFalse);
    expect(atRest(rows.last), isTrue);
    // Before the outgoing phase ends every on-screen row has turned away.
    await tester.pump(Duration(
        milliseconds: WpTurnstileFeather.forwardOutPhaseMsFor(1 + rows.length) -
            (2 * step + 20) -
            10));
    for (final row in rows) {
      expect(atRest(row), isFalse);
    }
  });

  testWidgets('opening a demo uses WpPhonePageRoute not MaterialPageRoute',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    final outgoingMax = _visibleHomeFeatherMax(tester);
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ApplicationBarDemo), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    final route =
        ModalRoute.of(tester.element(find.byType(ApplicationBarDemo)));
    expect(route, isA<WpPhonePageRoute<void>>());
    expect(route, isNot(isA<MaterialPageRoute<void>>()));
    final pageRoute = route! as WpPhonePageRoute<void>;
    expect(pageRoute.outgoingMaxIndex, outgoingMax);
    expect(route.transitionDuration, _homeToAppBarDuration(outgoingMax));
    expect(route.opaque, isFalse);
  });

  testWidgets(
      'TurnstileFeather forward-in shows title before later content index',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    final outgoingMax = _visibleHomeFeatherMax(tester);
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pump();
    final outPhase = WpTurnstileFeather.forwardOutPhaseMsFor(outgoingMax);
    await tester.pump(Duration(milliseconds: outPhase + 50));
    final title = tester.widget<Opacity>(find.descendant(
      of: find.byType(ApplicationBarDemo),
      matching: find.byKey(const ValueKey('wp-phone-title')),
    ));
    final content = tester.widget<Opacity>(find.descendant(
      of: find.byType(ApplicationBarDemo),
      matching: find.byKey(const ValueKey('wp-phone-content')),
    ));
    final header = tester.widget<Opacity>(find.descendant(
      of: find.byType(ApplicationBarDemo),
      matching: find.byKey(const ValueKey('wp-phone-header')),
    ));
    expect(header.opacity, 1);
    expect(title.opacity, 1);
    expect(content.opacity, 0);
  });

  testWidgets('incoming ApplicationBar stays hidden during outgoing phase',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(WpApplicationBar), findsNothing);
    expect(
        find.byKey(const ValueKey('wp-preview-hardware-back')), findsNothing);
  });

  testWidgets('hub rows feather independently during forward out',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final toggleTransform = tester.widget<Transform>(find.descendant(
      of: find.byKey(const ValueKey('wp-phone-entry-5')),
      matching: find.byType(Transform),
    ));
    final appBarTransform = tester.widget<Transform>(find.descendant(
      of: find.byKey(const ValueKey('wp-phone-entry-3')),
      matching: find.byType(Transform),
    ));
    expect(
      appBarTransform.transform.entry(0, 0).abs(),
      lessThan(toggleTransform.transform.entry(0, 0).abs()),
    );
  });

  testWidgets('escape returns to gallery home via sendKeyEvent',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'toggle switch');
    await tester.pumpAndSettle();
    expect(find.byType(ToggleSwitchDemo), findsOneWidget);
    await tester.tap(find.text('connections'));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ToggleSwitchDemo), findsNothing);
    expect(find.text('components'), findsOneWidget);
  });

  testWidgets('system back returns to the gallery home', (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'panorama');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PanoramaDemo), findsNothing);
    expect(find.text('components'), findsOneWidget);
  });

  testWidgets('preview hardware back pops a demo without Material chevrons',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'toggle switch');
    await tester.pumpAndSettle();
    expect(find.byType(ToggleSwitchDemo), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    await tester.tap(_hardwareBackIn(ToggleSwitchDemo));
    await tester.pumpAndSettle();
    expect(find.byType(ToggleSwitchDemo), findsNothing);
    expect(find.text('components'), findsOneWidget);
    expect(find.bySemanticsLabel('Hardware back'), findsNothing);
  });

  testWidgets(
      'gallery overflow Back closes menu first then pops ApplicationBarDemo',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pumpAndSettle();
    expect(find.byType(ApplicationBarDemo), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Open application menu'));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsNothing);
    expect(find.byType(ApplicationBarDemo), findsOneWidget);
    expect(find.byType(WpApplicationBar), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ApplicationBarDemo), findsNothing);
    expect(find.text('components'), findsOneWidget);
  });

  testWidgets('preview hardware back stays visible when overflow is open',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Open application menu'));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
    expect(_hardwareBackIn(ApplicationBarDemo), findsOneWidget);
    expect(find.bySemanticsLabel('Hardware back'), findsOneWidget);
  });

  testWidgets('preview hardware back closes overflow first then pops the page',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Open application menu'));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);

    await tester.tap(_hardwareBackIn(ApplicationBarDemo));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsNothing);
    expect(find.byType(ApplicationBarDemo), findsOneWidget);

    await tester.tap(_hardwareBackIn(ApplicationBarDemo));
    await tester.pumpAndSettle();
    expect(find.byType(ApplicationBarDemo), findsNothing);
    expect(find.text('components'), findsOneWidget);
  });

  testWidgets('reduced motion presents settled title and content',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery(disableAnimations: true));
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pump();
    final title = tester.widget<Opacity>(find.descendant(
      of: find.byType(ApplicationBarDemo),
      matching: find.byKey(const ValueKey('wp-phone-title')),
    ));
    final content = tester.widget<Opacity>(find.descendant(
      of: find.byType(ApplicationBarDemo),
      matching: find.byKey(const ValueKey('wp-phone-content')),
    ));
    expect(title.opacity, 1);
    expect(content.opacity, 1);
    expect(find.byType(WpApplicationBar), findsOneWidget);
  });

  testWidgets('reverse incoming paints home and hides leaving ApplicationBar',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await _tapGalleryEntry(tester, 'application bar');
    await tester.pumpAndSettle();
    expect(find.byType(WpApplicationBar), findsOneWidget);
    await tester.tap(_hardwareBackIn(ApplicationBarDemo));
    await tester.pump();
    await tester.pump(Duration(
      milliseconds: WpTurnstileFeather.backwardOutPhaseMsFor(2) + 100,
    ));
    expect(find.text('windows phone').hitTestable(), findsOneWidget);
    expect(find.text('application bar').hitTestable(), findsOneWidget);
    expect(find.byType(WpApplicationBar), findsNothing);
  });

  testWidgets('gallery text does not inherit WidgetsApp error typography',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());

    TextStyle inherited(Finder finder) =>
        DefaultTextStyle.of(tester.element(finder)).style;

    final header = inherited(find.text('windows phone'));
    expect(header.decoration, TextDecoration.none);
    expect(header.color, Colors.white);
    expect(header.fontFamily, wpPivotFontFamily);
    expect(header.fontWeight, FontWeight.w300);
    expect(header.debugLabel ?? '', isNot(contains('fallback')));

    final intro =
        tester.widget<Text>(find.textContaining('Experimental Flutter'));
    expect(intro.style?.decoration, TextDecoration.none);
    expect(intro.style?.color, const Color(0x99ffffff));

    final row = tester.widget<Text>(find.text('application bar'));
    expect(row.style?.decoration, TextDecoration.none);
    expect(row.style?.color, Colors.white);

    await _tapGalleryEntry(tester, 'application bar');
    await tester.pumpAndSettle();
    final message =
        tester.widget<Text>(find.text('Tap a command or open the menu.'));
    expect(message.style?.color, Colors.white);
    expect(message.style?.decoration, TextDecoration.none);
    expect(
      DefaultTextStyle.of(
              tester.element(find.text('Tap a command or open the menu.')))
          .style
          .decoration,
      TextDecoration.none,
    );
  });

  testWidgets(
      'view focus plus semantics on home does not read unlaid-out boxes',
      (tester) async {
    _phoneViewport(tester);
    await tester.pumpWidget(_gallery());
    await tester.pumpAndSettle();
    expect(find.text('windows phone'), findsOneWidget);
    expect(find.text('toggle switch'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    try {
      tester.binding.handleViewFocusChanged(
        ViewFocusEvent(
          viewId: tester.view.viewId,
          state: ViewFocusState.focused,
          direction: ViewFocusDirection.forward,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('windows phone'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });
}
