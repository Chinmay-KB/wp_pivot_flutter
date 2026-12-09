import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

/// Closed-form page turnstile (research/start-screen/turnstile-01/fit.py),
/// independent of the Matrix4 code: hinge h, camera distance d, centre
/// (cx, cy), angle in degrees; returns the projected point.
Offset model(Offset p, double angle,
    {double h = -96, double d = 2500, double cx = 240, double cy = 400}) {
  final t = angle * math.pi / 180;
  final a = p.dx - h;
  final x = h + a * math.cos(t);
  final z = a * math.sin(t);
  final s = d / (d - z);
  return Offset(cx + (x - cx) * s, cy + (p.dy - cy) * s);
}

double expoIn6(double p) => (math.exp(6 * p) - 1) / (math.exp(6) - 1);

class Tile {
  const Tile(this.id, this.rect);
  final String id;
  final Rect rect;
}

Widget page(WpStartTurnstileController c, List<Tile> tiles,
    {bool reduce = false}) {
  return MediaQuery(
    data: MediaQueryData(size: const Size(480, 800), disableAnimations: reduce),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 480,
          height: 800,
          child: WpStartTurnstile(
            controller: c,
            child: Stack(children: [
              for (final t in tiles)
                Positioned.fromRect(
                  rect: t.rect,
                  child: WpStartTurnstileItem(
                    id: t.id,
                    child: ColoredBox(
                      key: ValueKey(t.id),
                      color: const Color(0xFF2D89EF),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ),
  );
}

Offset corner(WidgetTester tester, String id, Offset local) =>
    tester.renderObject<RenderBox>(find.byKey(ValueKey(id))).localToGlobal(local);

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(480, 800);
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });
  const office = Tile('office', Rect.fromLTWH(246, 389, 99, 99));

  testWidgets('a lone item follows the closed-form page turnstile', (t) async {
    final c = WpStartTurnstileController();
    await t.pumpWidget(page(c, const [office]));
    c.exit();
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    final angle = 50 * expoIn6(240 / 250);
    for (final p in const [Offset(0, 0), Offset(99, 0), Offset(0, 99), Offset(99, 99)]) {
      final want = model(office.rect.topLeft + p, angle);
      final got = corner(t, 'office', p);
      expect((got - want).distance, lessThan(0.01), reason: 'corner $p');
    }
  });

  testWidgets('the model reproduces a recorded frame (r02 f13, Office)', (t) async {
    // Measured: left edge x=119 with height 111, right edge x=193 with
    // height 116. The fitted angle for this frame is about 48 degrees.
    final l = model(const Offset(246, 389), 48), lb = model(const Offset(246, 488), 48);
    final r = model(const Offset(345, 389), 48), rb = model(const Offset(345, 488), 48);
    expect(l.dx, closeTo(119, 3));
    expect(r.dx, closeTo(193, 3));
    expect(lb.dy - l.dy, closeTo(111, 3));
    expect(rb.dy - r.dy, closeTo(116, 3));
  });

  testWidgets('lower rows and right columns leave first, the tapped item last',
      (t) async {
    final c = WpStartTurnstileController();
    const tiles = [
      Tile('topLeft', Rect.fromLTWH(24, 56, 210, 210)),
      Tile('topRight', Rect.fromLTWH(357, 56, 99, 99)),
      Tile('bottomLeft', Rect.fromLTWH(24, 500, 210, 210)),
      Tile('bottomRight', Rect.fromLTWH(246, 500, 210, 210)),
    ];
    await t.pumpWidget(page(c, tiles));
    var done = false;
    c.exit(tapped: 'bottomRight').then((_) => done = true);
    await t.pump();
    // Delays: bottomLeft 0.14 * 277.5 = 39 ms (column); topRight and
    // topLeft wait for the 499.5 / 444 px row gap (over 140 ms); the tapped
    // tile goes after the last of them.
    await t.pump(const Duration(milliseconds: 100));
    Offset moved(String id) =>
        corner(t, id, Offset.zero) - tiles.firstWhere((x) => x.id == id).rect.topLeft;
    // The tapped tile has not started; the lowest other tile has.
    expect(moved('bottomRight').distance, lessThan(0.001));
    expect(moved('bottomLeft').distance, greaterThan(0));
    expect(moved('topLeft').distance, lessThan(0.001));
    await t.pump(const Duration(milliseconds: 140));
    expect(done, isFalse);
    expect(moved('bottomRight').distance, lessThan(0.001), reason: 'tapped starts at 181 + 80 ms');
    await t.pump(const Duration(milliseconds: 800));
    expect(done, isTrue);
    expect(c.isActive, isTrue, reason: 'the page stays gone until enter');
    var entered = false;
    c.enter().then((_) => entered = true);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(entered, isTrue);
    expect(c.isActive, isFalse);
    expect(moved('topLeft').distance, lessThan(0.001));
  });

  testWidgets('delays follow the fitted rates', (t) async {
    // Same column, one 111 px row apart: the lower item is 0.32 * 111 ms ahead.
    final c = WpStartTurnstileController();
    const upper = Tile('upper', Rect.fromLTWH(246, 278, 99, 99));
    await t.pumpWidget(page(c, const [upper, office]));
    c.exit();
    await t.pump();
    const at = 200.0;
    await t.pump(const Duration(milliseconds: 200));
    double angleOf(Tile tile, double delay) =>
        50 * expoIn6(((at - delay) / 250).clamp(0, 1));
    final wantUpper = model(upper.rect.topLeft, angleOf(upper, 0.32 * 111));
    final wantOffice = model(office.rect.topLeft, angleOf(office, 0));
    expect((corner(t, 'upper', Offset.zero) - wantUpper).distance, lessThan(0.05));
    expect((corner(t, 'office', Offset.zero) - wantOffice).distance, lessThan(0.05));
  });

  testWidgets('a tile cut by the bottom edge leaves with the lowest whole row',
      (t) async {
    // calendar-confirmation-01 r02 f12: Kid's Corner turns while the Photos
    // strip below it, cut by the screen edge, is still flat.
    final c = WpStartTurnstileController();
    const cut = Tile('cut', Rect.fromLTWH(24, 722, 432, 210));
    await t.pumpWidget(page(c, const [office, cut]));
    c.exit();
    await t.pump();
    const at = 200.0;
    await t.pump(const Duration(milliseconds: 200));
    double angleAt(double delay) =>
        50 * expoIn6(((at - delay) / 250).clamp(0, 1));
    // Office is the reference; the cut tile, lower and further left, gets no
    // row lead and the usual column lag.
    final colLag = 0.14 * (office.rect.center.dx - cut.rect.center.dx);
    final want = model(cut.rect.topLeft, angleAt(colLag));
    final wantOffice = model(office.rect.topLeft, angleAt(0));
    expect((corner(t, 'cut', Offset.zero) - want).distance, lessThan(0.05));
    expect((corner(t, 'office', Offset.zero) - wantOffice).distance,
        lessThan(0.05));
  });

  testWidgets('the entry uses its own fitted rates and duration', (t) async {
    // Same column, one 111 px row apart: on entry the lower item is
    // 0.224 * 111 ms ahead, and each turn lasts 300 ms.
    final c = WpStartTurnstileController();
    const upper = Tile('upper', Rect.fromLTWH(246, 278, 99, 99));
    await t.pumpWidget(page(c, const [upper, office]));
    c.exit();
    await t.pumpAndSettle();
    c.enter();
    await t.pump();
    const at = 120.0;
    await t.pump(const Duration(milliseconds: 120));
    double angleOf(double delay) =>
        -80 * expoIn6(1 - ((at - delay) / 300).clamp(0, 1));
    final wantUpper = model(upper.rect.topLeft, angleOf(0.224 * 111));
    final wantOffice = model(office.rect.topLeft, angleOf(0));
    expect((corner(t, 'upper', Offset.zero) - wantUpper).distance,
        lessThan(0.05));
    expect((corner(t, 'office', Offset.zero) - wantOffice).distance,
        lessThan(0.05));
  });

  testWidgets('reduced motion fades without turning', (t) async {
    final c = WpStartTurnstileController();
    await t.pumpWidget(page(c, const [office], reduce: true));
    c.exit();
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(corner(t, 'office', Offset.zero), office.rect.topLeft);
    await t.pump(const Duration(milliseconds: 200));
    expect(c.isActive, isTrue);
  });

  testWidgets('outside a turnstile an item paints unchanged', (t) async {
    await t.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: WpStartTurnstileItem(id: 'x', child: SizedBox(width: 10, height: 10)),
    ));
    expect(find.byType(SizedBox), findsOneWidget);
  });
}
