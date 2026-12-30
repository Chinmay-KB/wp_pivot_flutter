import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

Offset corner(WidgetTester tester, String id, Offset local) => tester
    .renderObject<RenderBox>(find.byKey(ValueKey(id)))
    .localToGlobal(local);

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
  const office = Tile('office', Rect.fromLTWH(246, 389, 99, 99));

  testWidgets('a lone item follows the closed-form page turnstile', (t) async {
    final c = WpStartTurnstileController();
    await t.pumpWidget(page(c, const [office]));
    c.exit();
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    final angle = 50 * expoIn6(240 / 250);
    for (final p in const [
      Offset(0, 0),
      Offset(99, 0),
      Offset(0, 99),
      Offset(99, 99)
    ]) {
      final want = model(office.rect.topLeft + p, angle);
      final got = corner(t, 'office', p);
      expect((got - want).distance, lessThan(0.01), reason: 'corner $p');
    }
  });

  testWidgets('the model reproduces a recorded frame (r02 f13, Office)',
      (t) async {
    // Measured: left edge x=119 with height 111, right edge x=193 with
    // height 116. The fitted angle for this frame is about 48 degrees.
    final l = model(const Offset(246, 389), 48),
        lb = model(const Offset(246, 488), 48);
    final r = model(const Offset(345, 389), 48),
        rb = model(const Offset(345, 488), 48);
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
        corner(t, id, Offset.zero) -
        tiles.firstWhere((x) => x.id == id).rect.topLeft;
    // The tapped tile has not started; the lowest other tile has.
    expect(moved('bottomRight').distance, lessThan(0.001));
    expect(moved('bottomLeft').distance, greaterThan(0));
    expect(moved('topLeft').distance, lessThan(0.001));
    await t.pump(const Duration(milliseconds: 140));
    expect(done, isFalse);
    expect(moved('bottomRight').distance, lessThan(0.001),
        reason: 'tapped starts at 181 + 80 ms');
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
    expect(
        (corner(t, 'upper', Offset.zero) - wantUpper).distance, lessThan(0.05));
    expect((corner(t, 'office', Offset.zero) - wantOffice).distance,
        lessThan(0.05));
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
    expect(
        (corner(t, 'upper', Offset.zero) - wantUpper).distance, lessThan(0.05));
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
      child:
          WpStartTurnstileItem(id: 'x', child: SizedBox(width: 10, height: 10)),
    ));
    expect(find.byType(SizedBox), findsOneWidget);
  });

  group('an outside clock, turning round and cost', () {
    const a = Tile('a', Rect.fromLTWH(24, 56, 210, 210));
    const b = Tile('b', Rect.fromLTWH(246, 389, 99, 99));
    const cc = Tile('c', Rect.fromLTWH(246, 500, 210, 210));
    const three = [a, b, cc];

    Future<WpStartTurnstileController> mount(WidgetTester t, List<Tile> tiles,
        {Probe? probe, bool blocksInput = true}) async {
      final c = WpStartTurnstileController();
      await t.pumpWidget(
          probePage(c, tiles, probe: probe, blocksInput: blocksInput));
      return c;
    }

    Matrix4 pose(WidgetTester t, String id) {
      final root = t.renderObject<RenderBox>(find.byType(WpStartTurnstile));
      return t
          .renderObject<RenderBox>(find.byKey(ValueKey(id)))
          .getTransformTo(root);
    }

    void expectPose(WidgetTester t, String id, List<double> want, String why) {
      final got = pose(t, id).storage;
      for (var i = 0; i < 16; i++) {
        expect(got[i], closeTo(want[i], 1e-9), reason: '$why $id entry $i');
      }
    }

    testWidgets('the matrix is unchanged for exit(), enter() and seek',
        (t) async {
      for (final viaSeek in [false, true]) {
        final c = await mount(t, three);
        final how = viaSeek ? 'seek' : 'ticker';
        Future<void> at(int ms) async {
          if (viaSeek) {
            c.seek(Duration(milliseconds: ms));
            await t.pump();
          } else {
            await t.pump(Duration(milliseconds: ms - clockMs));
          }
          clockMs = ms;
        }

        clockMs = 0;
        if (viaSeek) {
          c.prepareExit(tapped: 'a');
        } else {
          c.exit(tapped: 'a');
        }
        await t.pump();
        for (final ms in [100, 200, 300]) {
          await at(ms);
          for (final id in ['a', 'b', 'c']) {
            expectPose(t, id, oldPoses['exit@$ms $id']!, '$how exit@$ms');
          }
        }
        c.reset();
        await t.pump();
        clockMs = 0;
        if (viaSeek) {
          c.prepareEnter();
        } else {
          c.enter();
        }
        await t.pump();
        for (final ms in [60, 150]) {
          await at(ms);
          for (final id in ['a', 'b', 'c']) {
            expectPose(t, id, oldPoses['enter@$ms $id']!, '$how enter@$ms');
          }
        }
      }
    });

    testWidgets('seek shows the prepared run, clamps, and goes backwards',
        (t) async {
      final c = await mount(t, [b]);
      expect(WpStartTurnstileController().prepareExit(), Duration.zero);
      final len = c.prepareExit();
      expect(len, const Duration(milliseconds: 250));
      await t.pump();
      expect(c.isActive, isTrue);
      expect(await shows(t, b), isTrue, reason: 'time 0 is the page at rest');
      c.seek(const Duration(milliseconds: 200));
      await t.pump();
      final mid = pose(t, 'b').storage.toList();
      expect(corner(t, 'b', Offset.zero), isNot(b.rect.topLeft));
      c.seek(const Duration(seconds: 9));
      await t.pump();
      expect(await shows(t, b), isFalse, reason: 'the end of an exit: gone');
      c.seek(const Duration(milliseconds: 200));
      await t.pump();
      expect(await shows(t, b), isTrue, reason: 'back from the end');
      expect(pose(t, 'b').storage, mid);
      c.seek(-const Duration(seconds: 1));
      await t.pump();
      expect(corner(t, 'b', Offset.zero), b.rect.topLeft);
      c.reset();
      await t.pump();
      expect(await shows(t, b), isTrue);

      expect(c.prepareEnter(), const Duration(milliseconds: 300));
      await t.pump();
      expect(await shows(t, b), isFalse, reason: 'time 0 of an entry: not yet');
      c.seek(len * 10);
      await t.pump();
      expect(await shows(t, b), isTrue, reason: 'the end of an entry: at rest');
      expect(corner(t, 'b', Offset.zero), b.rect.topLeft);

      final empty = await mount(t, const []);
      expect(empty.prepareEnter(), Duration.zero);
    });

    testWidgets('turning back has no jump and ends at rest or gone', (t) async {
      for (final entering in [false, true]) {
        for (final fraction in [1 / 3, 2 / 3]) {
          final c = await mount(t, [b]);
          final total = entering ? 300 : 250;
          if (entering) {
            c.exit();
            await t.pumpAndSettle();
          }
          var turned = false;
          final first = entering ? c.enter() : c.exit();
          await t.pump();
          await t.pump(Duration(milliseconds: (total * fraction).round()));
          final before = pose(t, 'b').storage.toList();
          final turn = c.turnBack()..then((_) => turned = true);
          await t.pump();
          final after = pose(t, 'b').storage;
          for (var i = 0; i < 16; i++) {
            expect(after[i], closeTo(before[i], 1e-9),
                reason: 'entering $entering at $fraction: entry $i jumps');
          }
          await t.pump(const Duration(milliseconds: 20));
          final back = corner(t, 'b', Offset.zero).dx;
          final first20 = (before[12] - back).abs();
          expect(first20, greaterThan(0), reason: 'it moves');
          await first;
          expect(turned, isFalse);
          await t.pump(const Duration(seconds: 2));
          await turn;
          expect(turned, isTrue);
          if (entering) {
            expect(await shows(t, b), isFalse, reason: 'a turned entry: gone');
            expect(c.isActive, isTrue);
          } else {
            expect(await shows(t, b), isTrue, reason: 'a turned exit: at rest');
            expect(corner(t, 'b', Offset.zero), b.rect.topLeft);
            expect(c.isActive, isFalse);
          }
        }
      }
    });

    testWidgets('turning twice goes on forwards; a finished exit turns back',
        (t) async {
      final c = await mount(t, [b]);
      c.exit();
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      c.turnBack();
      await t.pump();
      await t.pump(const Duration(milliseconds: 30));
      final back = pose(t, 'b').storage[8];
      c.turnBack();
      await t.pump();
      await t.pump(const Duration(milliseconds: 30));
      expect(pose(t, 'b').storage[8].abs(), greaterThan(back.abs()),
          reason: 'forwards again, further turned');
      await t.pumpAndSettle();
      expect(await shows(t, b), isFalse);
      expect(c.isActive, isTrue, reason: 'the exit finished');

      var done = false;
      c.turnBack().then((_) => done = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(await shows(t, b), isTrue, reason: 'the run shows again');
      await t.pumpAndSettle();
      expect(done, isTrue);
      expect(c.isActive, isFalse);
      expect(await shows(t, b), isTrue);

      var none = false;
      c.turnBack().then((_) => none = true);
      await t.pump();
      expect(none, isTrue, reason: 'nothing to turn at rest');
    });

    testWidgets(
        'every future completes: turned, seeked, replaced, reset, disposed',
        (t) async {
      final c = await mount(t, [b]);
      final done = <String>[];
      Future<void> track(String name, Future<void> f) =>
          f.then((_) => done.add(name));
      track('exit', c.exit());
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      track('turn', c.turnBack());
      await t.pump();
      expect(done, ['exit'], reason: 'the turned run is over at the turn');
      track('enter', c.enter());
      await t.pump();
      expect(done, ['exit', 'turn'], reason: 'replacing ends the turn');
      c.seek(const Duration(milliseconds: 10));
      await t.pump();
      expect(done, ['exit', 'turn', 'enter']);
      track('exit2', c.exit());
      await t.pump();
      c.reset();
      await t.pump();
      expect(done.last, 'exit2');
      track('exit3', c.exit());
      await t.pump();
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(done.last, 'exit3');
    });

    testWidgets('an item built after an entry started turns by its place',
        (t) async {
      const late = Tile('late', Rect.fromLTWH(246, 278, 99, 99));
      final tiles = ValueNotifier<List<Tile>>([b]);
      final c = WpStartTurnstileController();
      await t.pumpWidget(ValueListenableBuilder<List<Tile>>(
        valueListenable: tiles,
        builder: (_, list, __) => probePage(c, list),
      ));
      c.exit();
      await t.pumpAndSettle();
      c.enter();
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      tiles.value = [b, late];
      await t.pump();
      await t.pump(const Duration(milliseconds: 70));
      // 120 ms into the entry; the late item is one row above the reference,
      // 0.224 * 111 ms behind it, as in the entry test.
      const at = 120.0;
      final angle = -80 * expoIn6(1 - ((at - 0.224 * 111) / 300).clamp(0, 1));
      final want = model(late.rect.topLeft, angle);
      expect((corner(t, 'late', Offset.zero) - want).distance, lessThan(0.05));
      expect(corner(t, 'late', Offset.zero), isNot(late.rect.topLeft));
      await t.pumpAndSettle();
      expect(corner(t, 'late', Offset.zero), late.rect.topLeft);
      expect(c.isActive, isFalse);
    });

    testWidgets('before its start an entry shows nothing, an exit is at rest',
        (t) async {
      const off = Tile('off', Rect.fromLTWH(24, 900, 99, 99));
      final c = await mount(t, [b, off]);
      // An item below the page is hidden by the layer's transform when 0.
      bool offShown() => ((itemLayer(t, 'off')! as TransformLayer)
                  .transform ??
              Matrix4.identity())
          .storage[0] != 0;
      c.prepareEnter();
      c.seek(const Duration(milliseconds: -1)); // same frame as the prepare
      await t.pump();
      expect(await shows(t, b), isFalse, reason: 'entry before its start');
      expect(offShown(), isFalse, reason: 'also an item below the page');
      c.seek(c.length * 2);
      await t.pump();
      expect(await shows(t, b), isTrue, reason: 'poses from 0 on are as before');
      expect(corner(t, 'b', Offset.zero), b.rect.topLeft);

      c.seek(const Duration(milliseconds: -50));
      var done = false;
      c.turnBack().then((_) => done = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      expect(done, isTrue);
      expect(c.isActive, isTrue, reason: 'an entry turned at its start: gone');
      expect(await shows(t, b), isFalse);

      c.prepareExit();
      c.seek(const Duration(milliseconds: -1));
      await t.pump();
      expect(await shows(t, b), isTrue, reason: 'exit before its start');
      expect(offShown(), isTrue, reason: 'also an item below the page');
      expect(corner(t, 'b', Offset.zero), b.rect.topLeft);
      done = false;
      c.turnBack().then((_) => done = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      expect(done, isTrue);
      expect(c.isActive, isFalse);
      expect(await shows(t, b), isTrue);
    });

    testWidgets('items built after an entry with nothing on the page turn',
        (t) async {
      final tiles = ValueNotifier<List<Tile>>(const []);
      final c = WpStartTurnstileController();
      await t.pumpWidget(ValueListenableBuilder<List<Tile>>(
        valueListenable: tiles,
        builder: (_, list, __) => probePage(c, list),
      ));
      expect(c.prepareEnter(), Duration.zero);
      c.seek(Duration.zero);
      await t.pump();
      tiles.value = [b];
      await t.pump();
      // With nothing on the page the delay counts from its lower right corner.
      final delay = 0.224 * (800 - b.rect.center.dy) +
          0.098 * (480 - b.rect.center.dx);
      expect(c.length.inMicroseconds / 1000, closeTo(delay + 300, 0.01),
          reason: 'the late item lengthened the run');
      c.seek(Duration(microseconds: ((delay + 150) * 1000).round()));
      await t.pump();
      final want = model(b.rect.topLeft, -80 * expoIn6(1 - 150 / 300));
      expect((corner(t, 'b', Offset.zero) - want).distance, lessThan(0.05));
      c.seek(c.length);
      await t.pump();
      expect(corner(t, 'b', Offset.zero), b.rect.topLeft);
      expect(await shows(t, b), isTrue);
    });

    testWidgets('blocksInput false leaves a tap to the app', (t) async {
      for (final blocks in [true, false]) {
        var taps = 0;
        final c = await mount(t, [b],
            probe: Probe(onTap: () => taps++), blocksInput: blocks);
        c.exit();
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        await t.tapAt(const Offset(30, 30));
        expect(taps, blocks ? 0 : 1, reason: 'blocksInput $blocks');
        c.reset();
        await t.pump();
      }
    });

    testWidgets('a tick paints neither the items nor what lies outside them',
        (t) async {
      final probe = Probe();
      final c = await mount(t, three, probe: probe);
      for (final id in ['a', 'b', 'c']) {
        expect(itemLayer(t, id), isNull,
            reason: 'no layer at rest');
      }
      c.exit(tapped: 'a');
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(probe.tiles.values.every((n) => n > 0), isTrue);
      expect(itemLayer(t, 'a'), isA<TransformLayer>(), reason: 'a layer in a run');
      probe.tiles.updateAll((_, __) => 0);
      probe.neighbour = 0;
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(probe.tiles.values.toList(), [0, 0, 0],
          reason: 'items painted during the run');
      expect(probe.neighbour, 0, reason: 'a neighbour painted during the run');
      await t.pumpAndSettle();
      c.enter();
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      probe.tiles.updateAll((_, __) => 0);
      probe.neighbour = 0;
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(probe.tiles.values.toList(), [0, 0, 0]);
      expect(probe.neighbour, 0);
      await t.pumpAndSettle();
      expect(itemLayer(t, 'a'), isNull,
          reason: 'no layer after the run');
    });
  });
}

int clockMs = 0;

/// The layer of the item around the tile [id], null when it has none.
Layer? itemLayer(WidgetTester t, String id) =>
    t.renderObject(find.byKey(ValueKey(id))).parent!.debugLayer;

/// Paint counters and a tap target for the probe page.
class Probe {
  Probe({this.onTap});
  final VoidCallback? onTap;
  final Map<String, int> tiles = {};
  int neighbour = 0;
}

class _Counter extends CustomPainter {
  _Counter(this.count, this.color);
  final VoidCallback count;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    count();
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Counter old) => false;
}

final shot = GlobalKey();

/// [page] with a repaint boundary to read pixels from, tiles that count their
/// paints, a neighbour outside the items that counts its paints (no boundary
/// of its own), and a tap target at the top left.
Widget probePage(WpStartTurnstileController c, List<Tile> tiles,
    {Probe? probe, bool blocksInput = true}) {
  probe ??= Probe();
  return MediaQuery(
    data: const MediaQueryData(size: Size(480, 800)),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 480,
          height: 800,
          child: RepaintBoundary(
            key: shot,
            child: WpStartTurnstile(
              controller: c,
              blocksInput: blocksInput,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Counter(
                        () => probe!.neighbour++, const Color(0xFF101010)),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: 60,
                  height: 60,
                  child: GestureDetector(onTap: probe.onTap),
                ),
                for (final t in tiles)
                  Positioned.fromRect(
                    rect: t.rect,
                    child: WpStartTurnstileItem(
                      id: t.id,
                      child: CustomPaint(
                        key: ValueKey(t.id),
                        painter: _Counter(
                          () =>
                              probe!.tiles[t.id] = (probe.tiles[t.id] ?? 0) + 1,
                          const Color(0xFF2D89EF),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Whether the tile's centre shows a colour on screen now.
Future<bool> shows(WidgetTester t, Tile tile) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(shot));
  final centre = tile.rect.center;
  return (await t.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final i = (centre.dy.floor() * image.width + centre.dx.floor()) * 4;
    // The neighbour is dark grey; the tiles are blue.
    return data!.getUint8(i + 2) > 0xA0;
  }))!;
}

/// Poses of the code before this change (items a, b, c; exit with 'a' tapped
/// at 100, 200, 300 ms; entry at 60 and 150 ms): the child's transform to
/// the turnstile, 16 entries each.
// dart format off
const oldPoses = <String, List<double>>{
  'exit@100 a': [
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    24.0,
    56.0,
    0.0,
    1.0
  ],
  'exit@100 b': [
    0.9996723900371312,
    -0.000536642075890024,
    0.00335401297431265,
    -0.00000134160518972506,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.09935347300144852,
    -0.15999910004522647,
    0.9999943752826653,
    -0.00039999775011306614,
    245.88795739269887,
    388.8164684100456,
    1.1470724372149264,
    0.999541171025114
  ],
  'exit@100 c': [
    0.9976773845876244,
    -0.003477358649122584,
    0.02173349155701615,
    -0.00000869339662280646,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.11771081633561756,
    -0.15996220796433566,
    0.999763799777098,
    -0.0003999055199108392,
    245.2056655289676,
    498.8107433420001,
    7.432854112499523,
    0.9970268583550002
  ],
  'exit@200 a': [
    0.9993285765674003,
    -0.001080999556399295,
    0.006756247227495593,
    -0.000002702498890998237,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.10275405615241462,
    -0.15999634820819839,
    0.9999771763012398,
    -0.00039999087052049594,
    23.91942918808803,
    55.87028005323208,
    0.8107496672994712,
    0.9996757001330802
  ],
  'exit@200 b': [
    0.9926445807569336,
    -0.009387749111606888,
    0.05867343194754305,
    -0.00002346937277901722,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.15450804604903723,
    -0.15972435683582364,
    0.9982772302238978,
    -0.0003993108920895591,
    243.48444661887132,
    385.7893898038305,
    20.06631372605972,
    0.9919734745095761
  ],
  'exit@200 c': [
    0.9412454485856192,
    -0.04133790885825078,
    0.2583619303640674,
    -0.00010334477214562697,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.3511025569785221,
    -0.15456771102409117,
    0.9660481939005697,
    -0.00038641927756022794,
    225.9059434162818,
    485.86243517047825,
    88.35978018451105,
    0.9646560879261956
  ],
  'exit@300 a': [
    0.9861532632812475,
    -0.015370033959761028,
    0.09606271224850642,
    -0.00003842508489940257,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.1916187394795884,
    -0.15926004538513666,
    0.9953752836571041,
    -0.00039815011346284166,
    22.338391593749712,
    54.15559592482868,
    11.52752546982077,
    0.9953889898120717
  ],
  'exit@300 b': [
    0.724990191030053,
    -0.09921653924383149,
    0.6201033702739468,
    -0.0002480413481095787,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.6954173012732766,
    -0.1255232183322163,
    0.784520114576352,
    -0.0003138080458305408,
    151.9466453322781,
    355.0679435786096,
    212.07535263368982,
    0.915169858946524
  ],
  'exit@300 c': [
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    246.0,
    500.0,
    0.0,
    1.0
  ],
  'enter@60 a': [
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    24.0,
    56.0,
    0.0,
    1.0
  ],
  'enter@60 b': [
    0.6308637593791153,
    0.13354888501536402,
    -0.8346805313460252,
    0.0003338722125384101,
    0.0,
    1.0,
    0.0,
    0.0,
    0.781810026222515,
    -0.08811750853918351,
    0.5507344283698969,
    -0.0002202937713479588,
    119.75540570765739,
    434.67371867525446,
    -285.4607417203406,
    1.1141842966881361
  ],
  'enter@60 c': [
    0.9528334561768776,
    0.06496717574093382,
    -0.4060448483808364,
    0.00016241793935233456,
    0.0,
    1.0,
    0.0,
    0.0,
    0.3183149459105339,
    -0.14621650411717077,
    0.9138531507323173,
    -0.00036554126029292696,
    229.8690420124922,
    522.2187741033995,
    -138.86733814624606,
    1.0555469352584985
  ],
  'enter@150 a': [
    0.7761572346801642,
    0.11292990456636101,
    -0.7058119035397563,
    0.0002823247614159025,
    0.0,
    1.0,
    0.0,
    0.0,
    0.6378055715134829,
    -0.11334388671045562,
    0.7083992919403476,
    -0.00028335971677613905,
    -2.8611318383803024,
    69.55158854796332,
    -84.69742842477075,
    1.0338789713699084
  ],
  'enter@150 b': [
    1.0024994874586632,
    0.025545446103426697,
    -0.15965903814641685,
    0.00006386361525856675,
    0.0,
    1.0,
    0.0,
    0.0,
    0.06489050504594256,
    -0.15794755516745715,
    0.9871722197966072,
    -0.0003948688879186429,
    246.85482471086283,
    397.7365425673719,
    -54.60339104607456,
    1.0218413564184297
  ],
  'enter@150 c': [
    1.004160702528471,
    0.010587300324040394,
    -0.06617062702525246,
    0.000026468250810100988,
    0.0,
    1.0,
    0.0,
    0.0,
    -0.029618971918816017,
    -0.1596493315734475,
    0.9978083223340467,
    -0.0003991233289336187,
    247.42296026473701,
    503.6208567108219,
    -22.630354442636346,
    1.0090521417770546
  ],
};
// dart format on
