import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';
import 'package:wp_pivot_flutter/src/wp_progress_ring.dart';
import 'package:wp_pivot_flutter/src/wp_view_pixels.dart';

const ms = Duration(milliseconds: 1);

Widget host(
  Widget child, {
  bool reducedMotion = false,
  Size size = const Size(200, 200),
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  );
}

WpProgressRingPainter painterOf(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(WpProgressRing.paintKey)).painter!
        as WpProgressRingPainter;

void main() {
  test('geometry is the SDK theme sizes x 1.2, layout-rounded', () {
    expect(WpProgressRingMotion.ringSize, wpViewPx(57.5));
    expect(WpProgressRingMotion.dotSize, wpViewPx(6.5));
    expect(WpProgressRingMotion.dotMargin, wpViewPx(7.5));
    expect(WpProgressRingMotion.largeThreshold, wpViewPx(60));
    expect(WpProgressRingMotion.overlayOpacity, .8);
    // At rotation 0 a dot is up and to the left: 21.5 px each way.
    expect(WpProgressRingMotion.restOffset, const Offset(-21.5, -21.5));
  });

  test('storyboard timing', () {
    expect(WpProgressRingMotion.period, const Duration(milliseconds: 4305));
    expect(
      WpProgressRingMotion.beginTimes.map((d) => d.inMilliseconds),
      [0, 167, 334, 501, 668, 835],
    );
    // Dot 1 shows from 0 to 3.22 s, dot 6 from 0.835 to 4.055 s.
    expect(WpProgressRingMotion.opacityAt(0, Duration.zero), 1);
    expect(WpProgressRingMotion.opacityAt(0, ms * 3219), 1);
    expect(WpProgressRingMotion.opacityAt(0, ms * 3220), 0);
    expect(WpProgressRingMotion.opacityAt(5, ms * 834), 0);
    expect(WpProgressRingMotion.opacityAt(5, ms * 835), 1);
    expect(WpProgressRingMotion.opacityAt(5, ms * 4054), 1);
    expect(WpProgressRingMotion.opacityAt(5, ms * 4055), 0);
    // The loop repeats.
    expect(WpProgressRingMotion.opacityAt(0, ms * 4305), 1);
    expect(WpProgressRingMotion.opacityAt(5, ms * (4305 + 834)), 0);
  });

  test('angles hit the SDK key frames', () {
    const times = [0, 433, 1200, 1617, 2017, 2783, 3217];
    for (var dot = 0; dot < 6; dot++) {
      final begin = WpProgressRingMotion.beginTimes[dot];
      for (var k = 0; k < times.length; k++) {
        expect(
          WpProgressRingMotion.angleAt(dot, begin + ms * times[k]),
          closeTo(WpProgressRingMotion.angles[dot][k], 1e-9),
          reason: 'E${dot + 1}R at ${times[k]} ms',
        );
      }
    }
    expect(WpProgressRingMotion.angles[0], [-110, 10, 93, 205, 357, 439, 585]);
    expect(WpProgressRingMotion.angles[4][4], 331);
    expect(WpProgressRingMotion.angles[5][4], 325);
    // Held at the end, before the dot hides.
    expect(WpProgressRingMotion.angleAt(0, ms * 3218), 585);
  });

  test('segments are shaped by the key frame they end on', () {
    // 0 -> 0.433 s uses KeySpline 0.02,0.33,0.38,0.77 (not the first frame's).
    const spline = Cubic(0.02, 0.33, 0.38, 0.77);
    final mid = WpProgressRingMotion.angleAt(0, ms * 216.5);
    expect(mid, closeTo(-110 + 120 * spline.transform(.5), 1e-6));
    expect(
      mid,
      isNot(closeTo(
          -110 + 120 * const Cubic(.13, .21, .1, .7).transform(.5), 1e-3)),
    );
    // 0.433 -> 1.2 s and 2.017 -> 2.783 s are linear.
    expect(
      WpProgressRingMotion.angleAt(0, ms * (433 + 767 / 2)),
      closeTo(51.5, 1e-6),
    );
    expect(
      WpProgressRingMotion.angleAt(0, ms * (2017 + 766 / 2)),
      closeTo(398, 1e-6),
    );
    // 2.783 -> 3.217 s: 0,0,0.95,0.37, slow to start.
    const last = Cubic(0, 0, .95, .37);
    expect(
      WpProgressRingMotion.angleAt(0, ms * (2783 + 217)),
      closeTo(439 + 146 * last.transform(.5), 1e-6),
    );
  });

  test('dots turn clockwise about the ring centre', () {
    final radius = WpProgressRingMotion.restOffset.distance;
    for (final t in [0, 300, 900, 1800, 2900]) {
      final c = WpProgressRingMotion.dotCenter(0, ms * t);
      expect(c.distance, closeTo(radius, 1e-9));
      final a = WpProgressRingMotion.angleAt(0, ms * t) * math.pi / 180;
      expect(c.direction, closeTo(_wrap(-3 * math.pi / 4 + a), 1e-9));
    }
    // At 90 degrees clockwise the up-left dot is up-right.
    final at10 = WpProgressRingMotion.dotCenter(0, ms * 433);
    expect(at10.dx, lessThan(0));
    final at93 = WpProgressRingMotion.dotCenter(0, ms * 1200);
    expect(at93.dx, greaterThan(0));
    expect(at93.dy, lessThan(0));
  });

  testWidgets('five dots under 72 px wide, six from 72', (tester) async {
    await tester.pumpWidget(
      host(const WpProgressRing(), size: const Size(71, 71)),
    );
    await tester.pump(const Duration(milliseconds: 1000));
    expect(painterOf(tester).dots(const Size(71, 71)), hasLength(5));
    expect(WpProgressRingPainter.dotCount(71), 5);
    expect(WpProgressRingPainter.dotCount(72), 6);
    await tester.pumpWidget(host(const WpProgressRing()));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(painterOf(tester).dots(const Size(200, 200)), hasLength(6));
  });

  testWidgets('stretches, keeps a 69 px minimum, centres the ring',
      (tester) async {
    await tester.pumpWidget(host(const WpProgressRing()));
    expect(tester.getSize(find.byType(WpProgressRing)), const Size(200, 200));
    expect(
      WpProgressRingPainter.ringRect(const Size(200, 200)),
      Rect.fromCenter(center: const Offset(100, 100), width: 69, height: 69),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: const Align(
          alignment: Alignment.topLeft,
          child: UnconstrainedBox(child: WpProgressRing()),
        ),
      ),
    );
    expect(tester.getSize(find.byType(WpProgressRing)), const Size(69, 69));
  });

  testWidgets('animates on the storyboard clock in the theme accent',
      (tester) async {
    await tester.pumpWidget(
      host(
        const WpPhoneTheme(
          data: WpPhoneThemeData(accentColor: Color(0xffe51400)),
          child: WpProgressRing(),
        ),
      ),
    );
    expect(painterOf(tester).color, const Color(0xffe51400));
    expect(painterOf(tester).backgroundColor, const Color(0xff000000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 433));
    expect(painterOf(tester).elapsed.inMilliseconds, closeTo(433, 1));
    // Only dots 1-3 have begun at 433 ms.
    expect(painterOf(tester).dots(const Size(200, 200)), hasLength(3));
    await tester.pump(const Duration(milliseconds: 4305));
    expect(painterOf(tester).elapsed.inMilliseconds, closeTo(433, 1));
  });

  testWidgets('inactive paints nothing and stops', (tester) async {
    await tester.pumpWidget(host(const WpProgressRing(isActive: false)));
    expect(painterOf(tester).dots(const Size(200, 200)), isEmpty);
    expect(tester.hasRunningAnimations, isFalse);
    final semantics = tester.getSemantics(find.byType(WpProgressRing));
    expect(semantics.value, isEmpty);
  });

  testWidgets('reduced motion holds the 1 s pose', (tester) async {
    await tester.pumpWidget(
      host(const WpProgressRing(), reducedMotion: true),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(painterOf(tester).elapsed, const Duration(seconds: 1));
    expect(painterOf(tester).dots(const Size(200, 200)), hasLength(6));
  });

  testWidgets('semantics report progress', (tester) async {
    await tester.pumpWidget(
      host(const WpProgressRing(semanticLabel: 'Loading mail')),
    );
    final semantics = tester.getSemantics(find.byType(WpProgressRing));
    expect(semantics.label, 'Loading mail');
    expect(semantics.value, 'In progress');
  });
}

double _wrap(double a) {
  var x = a % (2 * math.pi);
  if (x > math.pi) x -= 2 * math.pi;
  if (x <= -math.pi) x += 2 * math.pi;
  return x;
}
