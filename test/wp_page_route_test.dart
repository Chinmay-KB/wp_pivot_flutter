// Page transitions: the Toolkit storyboards (TK Transitions/Storyboards/*.xaml,
// Ms-PL), the TransitionFrame out-then-in order, and a numeric golden of each
// family's frames (repo convention #88: canonical JSON, compared per key).
// Re-record after an intended change with:
//   flutter test test/wp_page_route_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_toolkit_transitions.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

const _golden = 'test/goldens/wp_page_transitions.json';

double _expo(double exponent, SilverlightEasingMode mode, double t) =>
    SilverlightEasing.exponential(exponent: exponent, mode: mode).transform(t);

Object? _canonical(Object? v) {
  if (v is double) return double.parse(v.toStringAsFixed(4)) + 0.0;
  if (v is int) return v.toDouble();
  if (v is List) return v.map(_canonical).toList();
  if (v is Map) {
    return {for (final e in v.entries) e.key as String: _canonical(e.value)};
  }
  return v;
}

final _a = GlobalKey<NavigatorState>();

/// Two pages: A at the root and B pushed over it, both with [transition].
Widget _app({
  required WpPageTransition transition,
  bool reduceMotion = false,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(480, 800),
      disableAnimations: reduceMotion,
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: WpPhoneTheme(
        data: WpPhoneThemeData.dark(),
        child: Navigator(
          key: _a,
          onGenerateRoute: (_) => WpPageRoute<void>(
            transition: transition,
            builder: (_) => const _Page('A'),
          ),
        ),
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xff000000),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: ValueKey<String>('box-$name'),
            width: 480,
            height: 800,
          ),
        ),
      );
}

/// A page with a continuum element of [role] and three feather items.
class _ElementsPage extends StatelessWidget {
  const _ElementsPage(this.name, this.role);
  final String name;
  final WpContinuumRole role;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WpContinuumElement(
              role: role,
              child: SizedBox(
                  key: ValueKey<String>('$name-continuum'),
                  width: 200,
                  height: 40),
            ),
            for (var i = 0; i < 3; i++)
              WpTurnstileFeatherElement(
                order: i,
                maxOrder: 2,
                child: SizedBox(
                    key: ValueKey<String>('$name-item$i'),
                    width: 400,
                    height: 50),
              ),
          ],
        ),
      );
}

/// The transform the item is painted with by its feather.
Matrix4 _feather(WidgetTester tester, String key) => tester
    .widget<Transform>(find.descendant(
      of: find.ancestor(
        of: find.byKey(ValueKey<String>(key)),
        matching: find.byType(WpStaggeredSceneTransition),
      ),
      matching: find.byKey(const ValueKey<String>('wp-scene-transform')),
    ))
    .transform;

WpPageRoute<void> _route(String name, WpPageTransition transition) =>
    WpPageRoute<void>(transition: transition, builder: (_) => _Page(name));

/// The transform and opacity a page is drawn with: its own layer, then the
/// layer for the page above.
({Matrix4 matrix, double opacity}) _pose(WidgetTester tester, String name) {
  final box = find.byKey(ValueKey<String>('box-$name'));
  var matrix = Matrix4.identity();
  var opacity = 1.0;
  for (final layer in [WpPageRoute.ownKey, WpPageRoute.coveredKey]) {
    final view = tester.widget<WpStoryboardPoseView>(
        find.ancestor(of: box, matching: find.byKey(layer)));
    final pose = view.pose;
    if (!pose.isRest) {
      matrix = matrix.multiplied(pose.matrix(const Size(480, 800),
          centerOfRotation: view.centerOfRotation));
    }
    opacity *= pose.opacity;
  }
  return (matrix: matrix, opacity: opacity);
}

Offset _project(Matrix4 m, Offset p) {
  final x = m.entry(0, 0) * p.dx + m.entry(0, 1) * p.dy + m.entry(0, 3);
  final y = m.entry(1, 0) * p.dx + m.entry(1, 1) * p.dy + m.entry(1, 3);
  final w = m.entry(3, 0) * p.dx + m.entry(3, 1) * p.dy + m.entry(3, 3);
  return Offset(x / w, y / w);
}

List<double> _corners(Matrix4 m) => [
      for (final p in const [
        Offset(0, 0),
        Offset(480, 0),
        Offset(0, 800),
        Offset(480, 800),
      ]) ...[
        _project(m, p).dx,
        _project(m, p).dy,
      ],
    ];

void main() {
  group('Toolkit storyboards', () {
    Duration ms(int v) => Duration(milliseconds: v);

    test(
        'TurnstileForwardIn: RotationY -80 → 0 by 350 ms, expo 6 out; '
        'shown by 10 ms; hinge at the left edge', () {
      const s = WpToolkitStoryboards.turnstileForwardIn;
      expect(s.duration, ms(350));
      expect(s.centerOfRotation, const Offset(0, 0.5));
      expect(s.poseAt(Duration.zero).rotationY, -80);
      expect(
        s.poseAt(ms(175)).rotationY,
        closeTo(-80 + 80 * _expo(6, SilverlightEasingMode.easeOut, 0.5), 1e-9),
      );
      expect(s.poseAt(ms(5)).opacity, closeTo(0.5, 1e-9));
      expect(s.poseAt(ms(10)).opacity, 1);
    });

    test(
        'Turnstile out: forward to 50°, backward to -80°, 250 ms expo 6 in; '
        'gone between 240 and 250 ms', () {
      for (final (s, to) in [
        (WpToolkitStoryboards.turnstileForwardOut, 50.0),
        (WpToolkitStoryboards.turnstileBackwardOut, -80.0),
      ]) {
        expect(s.duration, ms(250));
        expect(s.leaves, isTrue);
        expect(
          s.poseAt(ms(125)).rotationY,
          closeTo(to * _expo(6, SilverlightEasingMode.easeIn, 0.5), 1e-9),
        );
        expect(s.poseAt(ms(240)).opacity, 1);
        expect(s.poseAt(ms(245)).opacity, closeTo(0.5, 1e-9));
        expect(s.poseAt(ms(250)).opacity, 0);
      }
      expect(
          WpToolkitStoryboards.turnstileBackwardIn
              .poseAt(Duration.zero)
              .rotationY,
          50);
    });

    test(
        'Slide: 200 px, expo 6 out on translate and opacity; '
        'vertical 350/250 ms, horizontal 500/300 ms', () {
      final e = _expo(6, SilverlightEasingMode.easeOut, 0.5);
      // (storyboard, length, horizontal, from, to)
      final cases = [
        (WpToolkitStoryboards.slideUpFadeIn, 350, false, 200.0, 0.0),
        (WpToolkitStoryboards.slideUpFadeOut, 250, false, 0.0, -200.0),
        (WpToolkitStoryboards.slideDownFadeIn, 350, false, -200.0, 0.0),
        (WpToolkitStoryboards.slideDownFadeOut, 250, false, 0.0, 200.0),
        (WpToolkitStoryboards.slideLeftFadeIn, 500, true, 200.0, 0.0),
        (WpToolkitStoryboards.slideLeftFadeOut, 300, true, 0.0, -200.0),
        (WpToolkitStoryboards.slideRightFadeIn, 500, true, -200.0, 0.0),
        (WpToolkitStoryboards.slideRightFadeOut, 300, true, 0.0, 200.0),
      ];
      for (final (s, length, horizontal, from, to) in cases) {
        expect(s.duration, ms(length), reason: s.name);
        final start = s.poseAt(Duration.zero);
        final mid = s.poseAt(ms(length ~/ 2));
        final at0 = horizontal ? start.translateX : start.translateY;
        final atMid = horizontal ? mid.translateX : mid.translateY;
        final across = horizontal ? mid.translateY : mid.translateX;
        expect(at0, from, reason: s.name);
        expect(atMid, closeTo(from + (to - from) * e, 1e-9), reason: s.name);
        expect(across, 0, reason: s.name);
        expect(mid.opacity, closeTo(s.leaves ? 1 - e : e, 1e-9),
            reason: s.name);
      }
    });

    test(
        'Rotate: 250 ms; in from ±90/±180 (expo 1 out), out to ∓ (expo 1 '
        'in); opacity on a sine ease out', () {
      final sine = const SilverlightEasing.sine().transform(0.5);
      final cases = [
        (WpToolkitStoryboards.rotateIn90Clockwise, 90.0, 0.0),
        (WpToolkitStoryboards.rotateIn90Counterclockwise, -90.0, 0.0),
        (WpToolkitStoryboards.rotateIn180Clockwise, 180.0, 0.0),
        (WpToolkitStoryboards.rotateIn180Counterclockwise, -180.0, 0.0),
        (WpToolkitStoryboards.rotateOut90Clockwise, 0.0, -90.0),
        (WpToolkitStoryboards.rotateOut90Counterclockwise, 0.0, 90.0),
        (WpToolkitStoryboards.rotateOut180Clockwise, 0.0, -180.0),
        (WpToolkitStoryboards.rotateOut180Counterclockwise, 0.0, 180.0),
      ];
      for (final (s, from, to) in cases) {
        expect(s.duration, ms(250), reason: s.name);
        final mode = s.leaves
            ? SilverlightEasingMode.easeIn
            : SilverlightEasingMode.easeOut;
        expect(s.poseAt(ms(125)).rotationZ,
            closeTo(from + (to - from) * _expo(1, mode, 0.5), 1e-9),
            reason: s.name);
        expect(s.poseAt(ms(125)).opacity,
            closeTo(s.leaves ? 1 - sine : sine, 1e-9),
            reason: s.name);
      }
    });

    test(
        'Roll: RotationZ 0 → 45 by 300 ms (expo 6 out) → 90 by 600 ms '
        '(linear); no opacity track', () {
      const s = WpToolkitStoryboards.roll;
      expect(s.duration, ms(600));
      expect(s.poseAt(ms(150)).rotationZ,
          closeTo(45 * _expo(6, SilverlightEasingMode.easeOut, 0.5), 1e-9));
      expect(s.poseAt(ms(450)).rotationZ, closeTo(67.5, 1e-9));
      expect(s.poseAt(ms(600)).opacity, 1);
    });

    test(
        'RotationZ sign: positive turns the page anticlockwise on screen '
        '(RotateIn90Clockwise starts at 90 and turns clockwise to rest)', () {
      const pose = WpStoryboardPose(rotationZ: 90);
      final m = pose.matrix(const Size(480, 800));
      // About the centre (240, 400): the top-centre point (240, 0) goes to
      // the left of centre when turned anticlockwise.
      final top = _project(m, const Offset(240, 0));
      expect(top.dx, closeTo(-160, 1e-6));
      expect(top.dy, closeTo(400, 1e-6));
    });

    test(
        'RotationY sign: the turnstile in (-80) swings the free right edge '
        'away from the viewer; the hinge stays put', () {
      const pose = WpStoryboardPose(rotationY: -40);
      final m = pose.matrix(const Size(480, 800),
          centerOfRotation: const Offset(0, 0.5));
      // Hinge (left edge) fixed.
      expect(_project(m, const Offset(0, 400)).dx, closeTo(0, 1e-6));
      // The right edge, farther away, is drawn shorter than the left.
      final rightTop = _project(m, const Offset(480, 0));
      final rightBottom = _project(m, const Offset(480, 800));
      expect(rightBottom.dy - rightTop.dy, lessThan(800));
      expect(rightTop.dx, lessThan(480));
    });
  });

  group('WpPageRoute', () {
    testWidgets(
        'push: the page below plays its forward out, then the new '
        'page its forward in; the new page is hidden until then',
        (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      _a.currentState!.push(_route('B', WpPageTransition.turnstile));
      await tester.pump();
      // Push lasts 250 + 350 ms.
      await tester.pump(const Duration(milliseconds: 125));
      final a = _pose(tester, 'A');
      final b = _pose(tester, 'B');
      expect(a.opacity, 1);
      expect(b.opacity, 0);
      // A has turned partway toward 50°: its right edge moved.
      expect(_project(a.matrix, const Offset(480, 0)).dx, isNot(480));
      // 260 ms: 10 ms into the in, which is shown by then.
      await tester.pump(const Duration(milliseconds: 135));
      expect(_pose(tester, 'A').opacity, 0);
      expect(_pose(tester, 'B').opacity, 1);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_pose(tester, 'B').matrix, Matrix4.identity());
    });

    testWidgets(
        'push lasts the new page\'s out + in; pop its backward out + '
        'in', (tester) async {
      final slide = WpPageTransition.slide(WpSlideDirection.left);
      expect(slide.pushDuration, const Duration(milliseconds: 800));
      expect(slide.popDuration, const Duration(milliseconds: 800));
      expect(WpPageTransition.turnstile.pushDuration,
          const Duration(milliseconds: 600));
      expect(WpPageTransition.swivel.popDuration,
          const Duration(milliseconds: 600));
      expect(WpPageTransition.roll.pushDuration,
          const Duration(milliseconds: 600));
      expect(WpPageTransition.rotate.pushDuration,
          const Duration(milliseconds: 500));
    });

    testWidgets(
        'pop: the leaving page plays its backward out, then the page '
        'below its backward in', (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      _a.currentState!.push(_route('B', WpPageTransition.turnstile));
      await tester.pumpAndSettle();
      _a.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 125));
      expect(_pose(tester, 'B').opacity, 1);
      expect(_pose(tester, 'A').opacity, 0);
      // 260 ms: 10 ms into the in, which is shown by then.
      await tester.pump(const Duration(milliseconds: 135));
      expect(_pose(tester, 'B').opacity, 0);
      expect(_pose(tester, 'A').opacity, 1);
      // A turns back from 50°.
      expect(_project(_pose(tester, 'A').matrix, const Offset(480, 0)).dx,
          isNot(closeTo(480, 1)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('box-B')), findsNothing);
      expect(_pose(tester, 'A').matrix, Matrix4.identity());
    });

    testWidgets(
        'mixed push: a roll page over a turnstile page appears when '
        'the turnstile out ends, not at the end of the roll slot',
        (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      _a.currentState!.push(_route('B', WpPageTransition.roll));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(_pose(tester, 'A').opacity, 1);
      expect(_pose(tester, 'B').opacity, 0);
      await tester.pump(const Duration(milliseconds: 20));
      expect(_pose(tester, 'A').opacity, 0);
      expect(_pose(tester, 'B').opacity, 1);
      expect(_pose(tester, 'B').matrix, Matrix4.identity());
    });

    testWidgets(
        'mixed pop: the page below plays its own backward in after '
        'the leaving page\'s out', (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      _a.currentState!.push(_route('B', WpPageTransition.roll));
      await tester.pumpAndSettle();
      _a.currentState!.pop();
      await tester.pump();
      // Roll out: 600 ms. Then A's TurnstileBackwardIn: 350 ms.
      await tester.pump(const Duration(milliseconds: 590));
      expect(_pose(tester, 'B').opacity, 1);
      expect(_pose(tester, 'A').opacity, 0);
      await tester.pump(const Duration(milliseconds: 185));
      final a = _pose(tester, 'A');
      expect(a.opacity, 1);
      final rotationY = WpToolkitStoryboards.turnstileBackwardIn
          .poseAt(const Duration(milliseconds: 175))
          .rotationY;
      final expected = WpStoryboardPose(rotationY: rotationY)
          .matrix(const Size(480, 800), centerOfRotation: const Offset(0, 0.5));
      expect(_corners(a.matrix),
          [for (final c in _corners(expected)) closeTo(c, 1e-6)]);
      // 950 ms in all.
      await tester.pump(const Duration(milliseconds: 170));
      expect(find.byKey(const ValueKey('box-B')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
      expect(find.byKey(const ValueKey('box-B')), findsNothing);
    });

    testWidgets('a message box over a page leaves the page still',
        (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      final context = tester.element(find.byKey(const ValueKey('box-A')));
      showWpMessageBox(context: context, title: 'T', primaryButtonText: 'ok');
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        final a = _pose(tester, 'A');
        expect(a.opacity, 1);
        expect(a.matrix, Matrix4.identity());
      }
    });

    testWidgets(
        'a route below that is not a WpPageRoute stays still and the '
        'new page starts its in at once', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(480, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            key: nav,
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, __, ___) => const _Page('A'),
            ),
          ),
        ),
      ));
      nav.currentState!.push(_route('B', WpPageTransition.turnstile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 5));
      expect(_pose(tester, 'B').opacity, closeTo(0.5, 0.01));
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('box-A')),
          matching: find.byType(WpStoryboardPoseView),
        ),
        findsNothing,
      );
      expect(
          tester.getTopLeft(find.byKey(const ValueKey('box-A'))), Offset.zero);
    });

    testWidgets('reduced motion: pages switch at once', (tester) async {
      await tester.pumpWidget(
          _app(transition: WpPageTransition.turnstile, reduceMotion: true));
      _a.currentState!.push(_route('B', WpPageTransition.turnstile));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('box-A')), findsNothing);
      expect(_pose(tester, 'B').matrix, Matrix4.identity());
      expect(_pose(tester, 'B').opacity, 1);
    });

    testWidgets('the hidden page ignores taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(transition: WpPageTransition.turnstile));
      _a.currentState!.push(WpPageRoute<void>(
        builder: (_) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => taps++,
          child: const _Page('B'),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(240, 400));
      expect(taps, 0);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(240, 400));
      expect(taps, 1);
    });
  });

  group('elements', () {
    testWidgets(
        'continuum: the exit element falls away as the page below; '
        'the entrance element rises into place on the new page',
        (tester) async {
      await tester.pumpWidget(_app(transition: WpPageTransition.continuum));
      final nav = _a.currentState!;
      nav.pushReplacement(WpPageRoute<void>(
        transition: WpPageTransition.continuum,
        builder: (_) => const WpContinuumElement(
          role: WpContinuumRole.exit,
          child: SizedBox(key: ValueKey('exit'), width: 100, height: 40),
        ),
      ));
      await tester.pumpAndSettle();
      nav.push(WpPageRoute<void>(
        transition: WpPageTransition.continuum,
        builder: (_) => const WpContinuumElement(
          role: WpContinuumRole.entrance,
          child: SizedBox(key: ValueKey('entrance'), width: 100, height: 40),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final exit = tester.getTopLeft(find.byKey(const ValueKey('exit')));
      expect(exit.dy, greaterThan(0));
      expect(exit.dx, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 100));
      final entrance =
          tester.getTopLeft(find.byKey(const ValueKey('entrance')));
      expect(entrance.dx, lessThan(0));
      expect(entrance.dy, greaterThan(0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(const ValueKey('entrance'))),
          Offset.zero);
    });

    testWidgets('feather: items leave in order, item 0 first', (tester) async {
      Widget items() => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                WpTurnstileFeatherElement(
                  order: i,
                  maxOrder: 2,
                  child: SizedBox(key: ValueKey('i$i'), width: 400, height: 50),
                ),
            ],
          );
      await tester
          .pumpWidget(_app(transition: WpPageTransition.turnstileFeather));
      _a.currentState!.pushReplacement(WpPageRoute<void>(
        transition: WpPageTransition.turnstileFeather,
        builder: (_) => Align(alignment: Alignment.topLeft, child: items()),
      ));
      await tester.pumpAndSettle();
      _a.currentState!.push(_route('B', WpPageTransition.turnstileFeather));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      double rotation(int i) {
        final t = tester.widget<Transform>(find.descendant(
          of: find.ancestor(
            of: find.byKey(ValueKey('i$i')),
            matching: find.byType(WpStaggeredSceneTransition),
          ),
          matching: find.byKey(const ValueKey('wp-scene-transform')),
        ));
        return math
            .atan2(t.transform.entry(0, 2), t.transform.entry(0, 0))
            .abs();
      }

      expect(rotation(0), greaterThan(rotation(1)));
      expect(rotation(1), greaterThan(rotation(2)));
    });
  });

  testWidgets('golden: each family\'s frames', (tester) async {
    final families = <String, WpPageTransition>{
      'turnstile': WpPageTransition.turnstile,
      'turnstile_feather': WpPageTransition.turnstileFeather,
      'swivel': WpPageTransition.swivel,
      'slide_up': WpPageTransition.slide(WpSlideDirection.up),
      'slide_down': WpPageTransition.slide(WpSlideDirection.down),
      'slide_left': WpPageTransition.slide(WpSlideDirection.left),
      'slide_right': WpPageTransition.slide(WpSlideDirection.right),
      'rotate': WpPageTransition.rotate,
      'roll': WpPageTransition.roll,
      'continuum': WpPageTransition.continuum,
    };
    final actual = <String, Object?>{};
    Map<String, Object?> frame() {
      final a = _pose(tester, 'A'), b = _pose(tester, 'B');
      return {
        'a_opacity': a.opacity,
        'a_corners': _corners(a.matrix),
        'b_opacity': b.opacity,
        'b_corners': _corners(b.matrix),
      };
    }

    for (final entry in families.entries) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(transition: entry.value));
      _a.currentState!.push(_route('B', entry.value));
      await tester.pump();
      final push = entry.value.pushDuration.inMilliseconds;
      for (var i = 1; i <= 8; i++) {
        await tester
            .pump(Duration(milliseconds: push * i ~/ 8 - push * (i - 1) ~/ 8));
        actual['${entry.key}.push.t${push * i ~/ 8}'] = _canonical(frame());
      }
      await tester.pumpAndSettle();
      _a.currentState!.pop();
      await tester.pump();
      final pop = entry.value.popDuration.inMilliseconds;
      for (var i = 1; i < 8; i++) {
        await tester
            .pump(Duration(milliseconds: pop * i ~/ 8 - pop * (i - 1) ~/ 8));
        actual['${entry.key}.pop.t${pop * i ~/ 8}'] = _canonical(frame());
      }
      await tester.pumpAndSettle();
    }

    // Elements: A has an exit element and items; B an entrance element and
    // items. Offsets of the continuum elements, feather item transforms.
    for (final entry in {
      'continuum': WpPageTransition.continuum,
      'turnstile_feather': WpPageTransition.turnstileFeather,
    }.entries) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(transition: entry.value));
      _a.currentState!.pushReplacement(WpPageRoute<void>(
        transition: entry.value,
        builder: (_) => const _ElementsPage('A', WpContinuumRole.exit),
      ));
      await tester.pumpAndSettle();
      _a.currentState!.push(WpPageRoute<void>(
        transition: entry.value,
        builder: (_) => const _ElementsPage('B', WpContinuumRole.entrance),
      ));
      await tester.pump();
      final push = entry.value.pushDuration.inMilliseconds;
      for (var i = 1; i < 8; i++) {
        await tester
            .pump(Duration(milliseconds: push * i ~/ 8 - push * (i - 1) ~/ 8));
        final page = push * i ~/ 8 < 250 ? 'A' : 'B';
        actual['${entry.key}.elements.t${push * i ~/ 8}'] = _canonical({
          'continuum': [
            tester.getTopLeft(find.byKey(ValueKey('$page-continuum'))).dx,
            tester.getTopLeft(find.byKey(ValueKey('$page-continuum'))).dy,
          ],
          if (entry.value.featherElements)
            for (var j = 0; j < 3; j++)
              'item$j': _feather(tester, '$page-item$j').storage.toList(),
        });
      }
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
