import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart';

const titles = ['first', 'second', 'third', 'fourth'];

Widget pivot({
  Key? key,
  required PivotController controller,
  bool isLocked = false,
  bool reducedMotion = false,
  List<Widget>? children,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(480, 800),
        disableAnimations: reducedMotion,
      ),
      child: SizedBox(
        width: 480,
        height: 800,
        child: WpPivotView(
          key: key,
          title: 'LOCK',
          controller: controller,
          isLocked: isLocked,
          safeArea: false,
          tabTitles: titles,
          children: children ??
              List.generate(4, (i) => SizedBox.expand(child: Text('page $i'))),
        ),
      ),
    ),
  );
}

/// The header text widgets for [title] (there may be a wrapped copy).
Finder header(String title) => find.descendant(
      of: find.byType(TextButton),
      matching: find.text(title),
    );

double headerOpacity(WidgetTester tester, String title) {
  final opacities = tester.widgetList<Opacity>(
    find.ancestor(of: header(title).first, matching: find.byType(Opacity)),
  );
  return opacities.isEmpty ? 1 : opacities.first.opacity;
}

Future<void> swipeLeft(WidgetTester tester) async {
  // In steps: the Pivot consumes the sample that crosses its drag threshold.
  final gesture = await tester.startGesture(const Offset(400, 500));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(480, 800);
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  test('lock constants are the Toolkit LockablePivot values', () {
    const motion = PivotMotion();
    expect(motion.lockDuration, const Duration(milliseconds: 200));
    expect(motion.lockHeaderOffset, 20);
  });

  testWidgets('unlocked builds no fade wrappers', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    expect(
      find.descendant(
        of: find.byType(WpPivotView),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });

  testWidgets('locked: swipes, header taps and arrow keys do nothing',
      (tester) async {
    final controller = PivotController(length: 4, initialIndex: 1);
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pumpAndSettle();
    await swipeLeft(tester);
    expect(controller.index, 1);
    await tester.tap(header('third').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.index, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(controller.index, 1);
    expect(find.text('page 1'), findsOneWidget);

    // Unlocked, the same swipe moves on.
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    await swipeLeft(tester);
    expect(controller.index, 2);
  });

  testWidgets('a controller change while locked is reverted', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pumpAndSettle();
    controller.animateTo(2);
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(find.text('page 0'), findsOneWidget);
  });

  testWidgets('other headers fade out and move 20 px over 200 ms, linearly',
      (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    final x0 = tester.getTopLeft(header('second').first).dx;
    final selected0 = tester.getTopLeft(header('first').first).dx;

    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(headerOpacity(tester, 'second'), closeTo(.75, 1e-6));
    expect(tester.getTopLeft(header('second').first).dx, closeTo(x0 + 5, 1e-6));
    await tester.pump(const Duration(milliseconds: 50));
    expect(headerOpacity(tester, 'second'), closeTo(.5, 1e-6));
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), 0);
    expect(
        tester.getTopLeft(header('second').first).dx, closeTo(x0 + 20, 1e-6));
    // The selected header stays.
    expect(headerOpacity(tester, 'first'), 1);
    expect(tester.getTopLeft(header('first').first).dx, selected0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), 0);

    // Unlocking reverses it over another 200 ms.
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), closeTo(.5, 1e-6));
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), 1);
    expect(tester.getTopLeft(header('second').first).dx, x0);
  });

  testWidgets('an interrupted fade returns from where it was, over 200 ms',
      (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), closeTo(.5, 1e-6));
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Half of 0.5 -> 1 after half the fresh 200 ms.
    expect(headerOpacity(tester, 'second'), closeTo(.75, 1e-6));
    await tester.pump(const Duration(milliseconds: 100));
    expect(headerOpacity(tester, 'second'), 1);
  });

  testWidgets('fading headers ignore taps', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.ancestor(
        of: header('second').first,
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
  });

  testWidgets('reduced motion locks at once', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller, reducedMotion: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      pivot(controller: controller, isLocked: true, reducedMotion: true),
    );
    await tester.pump();
    expect(headerOpacity(tester, 'second'), 0);
  });

  testWidgets('locking mid-drag cancels the drag', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(400, 500));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getTopLeft(find.text('page 0')).dx, lessThan(-200));
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await gesture.moveBy(const Offset(-60, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(tester.getTopLeft(find.text('page 0')).dx, 0);
  });

  testWidgets('locking mid-transition lets it finish', (tester) async {
    final controller = PivotController(length: 4);
    await tester.pumpWidget(pivot(controller: controller));
    await tester.pumpAndSettle();
    controller.animateTo(1);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(pivot(controller: controller, isLocked: true));
    await tester.pumpAndSettle();
    expect(controller.index, 1);
    expect(find.text('page 1'), findsOneWidget);
  });

  testWidgets('locked, a horizontal gesture in the page wins the drag',
      (tester) async {
    for (final locked in [false, true]) {
      final controller = PivotController(length: 4);
      var dragged = 0.0;
      Widget page() => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => dragged += d.delta.dx,
            child: const SizedBox.expand(),
          );
      await tester.pumpWidget(
        pivot(
          key: ValueKey(locked),
          controller: controller,
          isLocked: locked,
          children: List.generate(4, (_) => page()),
        ),
      );
      await tester.pumpAndSettle();
      await swipeLeft(tester);
      if (locked) {
        // The pan has the whole 300 px drag less its own 36 px slop.
        expect(dragged, lessThan(-200));
        expect(controller.index, 0);
      } else {
        // The Pivot's 20 px threshold beats the pan's slop and it pages.
        expect(dragged, 0);
        expect(controller.index, 1);
      }
    }
  });
}
