// WpLiveTile behaviour (#130). Tiles here have a controller or
// `scheduled: false`, except the scheduler integration test at the end.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/scheduler.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_tile.dart';
import 'package:wp_pivot_flutter/src/wp_tilt_effect.dart';

WpTileFaceBuilder _solid(Color color) =>
    (context, size) => ColoredBox(color: color);

final _red = _solid(const Color(0xffff0000));
final _green = _solid(const Color(0xff00ff00));
final _blue = _solid(const Color(0xff0000ff));

final _flip = WpFlipTileContent(front: _red, back: _green);
final _flipDuration = WpLiveTileMotion.flipDuration.value;

Size _extent(WpTileSize size) => Size(
    size.columnSpan * 99.0 + (size.columnSpan - 1) * 12,
    size.rowSpan * 99.0 + (size.rowSpan - 1) * 12);

Widget _host(Widget tile, {WpTileSize size = WpTileSize.medium, bool tickers = true,
    bool disableAnimations = false}) {
  final extent = _extent(size);
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: tickers,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: extent.width, height: extent.height, child: tile),
        ),
      ),
    ),
  );
}

Iterable<int> _mountedFaces(WidgetTester tester) => [
      for (var i = 0; i < 9; i++)
        if (find.byKey(WpLiveTile.faceKey(i)).evaluate().isNotEmpty) i,
    ];

void main() {
  testWidgets('rests on the controller\'s initial face under an identity plane',
      (tester) async {
    final c = WpLiveTileController(initialFace: 1);
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c)));
    expect(_mountedFaces(tester), [1]);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform, Matrix4.identity());
    expect((c.isAttached, c.faceCount, c.faceIndex, c.isAnimating), (true, 2, 1, false));
  });

  testWidgets('a flip turns the old face out, then the new face in, and completes',
      (tester) async {
    final c = WpLiveTileController();
    var notified = 0;
    c.addListener(() => notified++);
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c)));

    var done = false;
    final future = c.advance()..then((_) => done = true);
    expect((c.faceIndex, c.isAnimating), (1, true), reason: 'faceIndex changes when the motion starts');
    expect(identical(c.advance(), future), isTrue, reason: 'advance while running returns the running motion');

    await tester.pump();
    await tester.pump(_flipDuration * 0.25);
    expect(_mountedFaces(tester), [0]);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform, isNot(Matrix4.identity()));
    await tester.pump(_flipDuration * 0.5);
    expect(_mountedFaces(tester), [1]);
    await tester.pump(_flipDuration * 0.25);
    expect(c.isAnimating, isTrue, reason: 'Flutter ends a motion on the first frame past its duration');
    await tester.pump(const Duration(milliseconds: 1));
    expect((done, c.isAnimating, c.faceIndex), (true, false, 1));
    expect(_mountedFaces(tester), [1]);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform, Matrix4.identity());
    expect(notified, greaterThanOrEqualTo(2));

    c.advance();
    await tester.pumpAndSettle();
    expect(c.faceIndex, 0, reason: 'wraps to the front');
  });

  testWidgets('a small flip tile has one face and never moves', (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.small, content: _flip, controller: c),
        size: WpTileSize.small));
    await c.advance();
    expect((c.faceCount, c.faceIndex, c.isAnimating), (1, 0, false));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('disposal mid-motion completes the future', (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c)));
    var done = false;
    c.advance().then((_) => done = true);
    await tester.pump(_flipDuration * 0.3);
    await tester.pumpWidget(_host(const SizedBox()));
    await tester.pump();
    expect((done, c.isAttached, c.faceIndex), (true, false, 1));
  });

  testWidgets('muting mid-motion completes the future and rests on the target',
      (tester) async {
    final c = WpLiveTileController();
    Widget tile({required bool tickers}) => _host(
        WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c),
        tickers: tickers);
    await tester.pumpWidget(tile(tickers: true));
    var done = false;
    c.advance().then((_) => done = true);
    await tester.pump(_flipDuration * 0.3);
    await tester.pumpWidget(tile(tickers: false));
    await tester.pump();
    expect((done, c.isAnimating, c.faceIndex), (true, false, 1));
    expect(_mountedFaces(tester), [1]);

    await c.advance();
    expect((c.faceIndex, c.isAnimating), (0, false), reason: 'muted: moves without motion');
  });

  testWidgets('jumpTo mid-motion stops it; a new motion is not ended by the old one',
      (tester) async {
    final c = WpLiveTileController();
    final content = WpCycleTileContent(frames: [_red, _green, _blue]);
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.wide, content: content, controller: c),
        size: WpTileSize.wide));
    var first = false;
    c.advance().then((_) => first = true);
    await tester.pump(const Duration(milliseconds: 50));
    c.jumpTo(2);
    var second = false;
    c.advance().then((_) => second = true);
    await tester.pump();
    expect((first, second, c.faceIndex, c.isAnimating), (true, false, 0, true));
    await tester.pumpAndSettle();
    expect((second, c.faceIndex), (true, 0));
  });

  testWidgets('a size change mid-motion snaps to rest; small goes to face 0',
      (tester) async {
    final c = WpLiveTileController();
    Widget tile(WpTileSize size) =>
        _host(WpLiveTile(size: size, content: _flip, controller: c), size: size);
    await tester.pumpWidget(tile(WpTileSize.medium));
    var done = false;
    c.advance().then((_) => done = true);
    await tester.pump(_flipDuration * 0.3);
    await tester.pumpWidget(tile(WpTileSize.small));
    await tester.pump();
    expect((done, c.isAnimating, c.faceIndex, c.faceCount), (true, false, 0, 1));
    expect(_mountedFaces(tester), [0]);
  });

  testWidgets('new content during a motion applies after it; at rest a rebuild keeps the face',
      (tester) async {
    final c = WpLiveTileController();
    Widget tile(WpLiveTileContent content) =>
        _host(WpLiveTile(size: WpTileSize.medium, content: content, controller: c));
    await tester.pumpWidget(tile(_flip));
    c.advance();
    await tester.pump(_flipDuration * 0.75);
    // A back-less flip has one face; it must not apply mid-motion.
    await tester.pumpWidget(tile(WpFlipTileContent(front: _blue)));
    expect((c.faceIndex, c.faceCount), (1, 2));
    await tester.pumpAndSettle();
    expect((c.faceIndex, c.faceCount), (0, 1), reason: 'applied at the end, clamped');

    // Inline closures are never ==, so each rebuild is new content.
    await tester.pumpWidget(tile(WpFlipTileContent(front: (_, __) => const SizedBox(), back: _red)));
    c.jumpTo(1);
    await tester.pump();
    await tester.pumpWidget(tile(WpFlipTileContent(front: (_, __) => const SizedBox(), back: _red)));
    await tester.pump();
    expect((c.faceIndex, c.isAnimating, tester.hasRunningAnimations), (1, false, false));
  });

  testWidgets('a parent rebuilding on the controller does not loop', (tester) async {
    final c = WpLiveTileController();
    var builds = 0, notified = 0;
    c.addListener(() => notified++);
    await tester.pumpWidget(_host(ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        builds++;
        // A new closure each build: content that is never ==.
        return WpLiveTile(
            size: WpTileSize.medium,
            controller: c,
            content: WpFlipTileContent(front: (_, __) => const SizedBox(), back: _red));
      },
    )));
    await tester.pumpAndSettle();
    expect((builds, notified), (1, 0));
  });

  testWidgets('reduced motion crossfades for the recorded duration', (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c),
        disableAnimations: true));
    var done = false;
    c.advance().then((_) => done = true);
    await tester.pump();
    await tester.pump(WpLiveTileMotion.reducedMotionCrossfade.value * 0.5);
    expect(_mountedFaces(tester), [0, 1]);
    double opacity(int face) => tester
        .widget<Opacity>(find.ancestor(of: find.byKey(WpLiveTile.faceKey(face)), matching: find.byType(Opacity)))
        .opacity;
    expect((opacity(0), opacity(1)), (0.5, 0.5));
    await tester.pump(WpLiveTileMotion.reducedMotionCrossfade.value * 0.5);
    await tester.pump(const Duration(milliseconds: 1));
    expect(done, isTrue);
    expect(_mountedFaces(tester), [1]);
  });

  testWidgets('cycle slides the next frame up and dims frames', (tester) async {
    final c = WpLiveTileController();
    final content = WpCycleTileContent(frames: [_red, _green]);
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: content, controller: c)));
    expect(find.byType(ColorFiltered), findsOneWidget);
    c.advance();
    await tester.pump();
    await tester.pump(WpLiveTileMotion.cycleSlideDuration.value * 0.5);
    expect(_mountedFaces(tester), [0, 1]);
    final old = tester.getRect(find.byKey(WpLiveTile.faceKey(0)));
    final next = tester.getRect(find.byKey(WpLiveTile.faceKey(1)));
    expect(old.top, lessThan(0));
    expect(next.top, moreOrLessEquals(old.bottom));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(WpLiveTile.faceKey(1))), Offset.zero & const Size(210, 210));
  });

  testWidgets('a queue rotates notifications, falls back to base, and badges every face',
      (tester) async {
    final c = WpLiveTileController();
    Widget tile(WpNotificationQueueContent content, [WpTileSize size = WpTileSize.medium]) =>
        _host(WpLiveTile(size: size, content: content, controller: c), size: size);
    final queue = WpNotificationQueueContent(base: _blue, badgeCount: 120, notifications: [
      WpTileNotification(id: 'a', builder: _red),
      WpTileNotification(id: 'b', builder: _green),
    ]);
    await tester.pumpWidget(tile(queue));
    expect((c.faceCount, find.text('99').evaluate().length), (2, 1));
    c.advance();
    await tester.pumpAndSettle();
    expect((c.faceIndex, find.text('99').evaluate().length), (1, 1));

    await tester.pumpWidget(tile(WpNotificationQueueContent(base: _blue)));
    await tester.pump();
    expect((c.faceIndex, c.faceCount, find.text('99').evaluate().isEmpty), (0, 1, true));
  });

  testWidgets('iconic hides a zero count and shows at most 99', (tester) async {
    Widget tile(int count) => _host(WpLiveTile(
        size: WpTileSize.medium,
        scheduled: false,
        content: WpIconicTileContent(icon: _red, count: count)));
    await tester.pumpWidget(tile(0));
    expect(find.byKey(const ValueKey<String>('wp-live-tile-count')), findsNothing);
    await tester.pumpWidget(tile(250));
    expect(find.text('99'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse, reason: 'no invented count motion');
  });

  testWidgets('a live tile inside a transparent, unlabelled WpTile taps and tilts mid-motion',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final c = WpLiveTileController();
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.square(
          dimension: 210,
          child: WpTile(
            color: const Color(0x00000000),
            semanticLabel: 'Photos',
            onTap: () => taps++,
            child: WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c),
          ),
        ),
      ),
    ));
    expect(find.byType(WpTiltEffect), findsOneWidget);
    c.advance();
    await tester.pump(_flipDuration * 0.3);
    final gesture = await tester.startGesture(const Offset(30, 30));
    await tester.pump(const Duration(milliseconds: 50));
    final tilted = find.descendant(of: find.byType(WpTiltEffect), matching: find.byType(Transform)).first;
    expect(tester.widget<Transform>(tilted).transform, isNot(Matrix4.identity()));
    await gesture.up();
    await tester.pumpAndSettle();
    expect((taps, c.faceIndex, c.isAnimating), (1, 1, false));
    final data = tester.getSemantics(find.bySemanticsLabel('Photos')).getSemanticsData();
    expect((data.label, data.hasAction(SemanticsAction.tap)), ('Photos', true));
    semantics.dispose();
  });

  testWidgets('jumpTo after deferred content clamps to the new face count', (tester) async {
    final c = WpLiveTileController();
    Widget tile(WpLiveTileContent content) =>
        _host(WpLiveTile(size: WpTileSize.wide, content: content, controller: c), size: WpTileSize.wide);
    await tester.pumpWidget(tile(WpCycleTileContent(frames: [_red, _green, _blue])));
    c.advance();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(tile(WpCycleTileContent(frames: [_blue])));
    c.jumpTo(2);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect((c.faceIndex, c.faceCount, c.isAnimating), (0, 1, false));
    expect(_mountedFaces(tester), [0]);
  });

  testWidgets('jumpTo the face already at rest does not notify', (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c)));
    var notified = 0;
    c.addListener(() => notified++);
    c.jumpTo(0);
    expect(notified, 0);
    c.jumpTo(1);
    expect(notified, 1);
  });

  testWidgets('a face that stays on screen keeps its State through a motion', (tester) async {
    final c = WpLiveTileController();
    final counts = <int, int>{};
    WpTileFaceBuilder counted(int id) => (context, size) => _Counted(id: id, counts: counts);
    final content = WpCycleTileContent(frames: [counted(0), counted(1)]);
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: content, controller: c)));
    c.advance();
    await tester.pumpAndSettle();
    expect(counts, {0: 1, 1: 1}, reason: 'face 0 kept from rest into the slide; face 1 from the slide into rest');

    final flip = WpFlipTileContent(front: counted(2), back: counted(3));
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: flip, controller: c)));
    c.jumpTo(0);
    await tester.pump();
    final before = Map.of(counts);
    c.advance();
    await tester.pump();
    await tester.pump(_flipDuration * 0.25);
    expect(counts[2], before[2], reason: 'the front keeps its State into the first half');
    await tester.pumpAndSettle();
    expect(counts[3], (before[3] ?? 0) + 1, reason: 'the back mounts once, at the midpoint');
  });

  group('as a schedule entry', () {
    WpLiveTileScheduleEntry entry(WidgetTester tester) =>
        tester.state(find.byType(WpLiveTile)) as WpLiveTileScheduleEntry;

    testWidgets('can advance only at rest, with faces, unmuted', (tester) async {
      Widget tile(WpLiveTileContent content, {WpTileSize size = WpTileSize.medium, bool tickers = true}) =>
          _host(WpLiveTile(size: size, content: content, scheduled: false), size: size, tickers: tickers);
      await tester.pumpWidget(tile(_flip));
      expect(entry(tester).canAdvance, isTrue);
      var done = false;
      entry(tester).advance().then((_) => done = true);
      await tester.pump();
      expect(entry(tester).canAdvance, isFalse, reason: 'mid-motion');
      await tester.pumpAndSettle();
      expect((done, entry(tester).canAdvance), (true, true));

      await tester.pumpWidget(tile(_flip, size: WpTileSize.small));
      expect(entry(tester).canAdvance, isFalse, reason: 'small');
      await tester.pumpWidget(tile(WpFlipTileContent(front: _red)));
      expect(entry(tester).canAdvance, isFalse, reason: 'one face');
      await tester.pumpWidget(tile(_flip, tickers: false));
      expect(entry(tester).canAdvance, isFalse, reason: 'muted');
    });

    testWidgets('cannot advance when scrolled out of its viewport', (tester) async {
      final scroll = ScrollController();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 210,
            height: 300,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(children: [
                SizedBox.square(
                    dimension: 210,
                    child: WpLiveTile(size: WpTileSize.medium, content: _flip, scheduled: false)),
                const SizedBox(height: 1000),
              ]),
            ),
          ),
        ),
      ));
      expect(entry(tester).canAdvance, isTrue);
      scroll.jumpTo(300);
      await tester.pump();
      expect(entry(tester).canAdvance, isFalse);
      scroll.jumpTo(100);
      await tester.pump();
      expect(entry(tester).canAdvance, isTrue, reason: 'partly visible');
    });
  });

  testWidgets('a tile under WpLiveTileScheduler flips after flipIntervalMedium',
      (tester) async {
    final interval = WpLiveTileMotion.flipIntervalMedium.value;
    expect(wpLiveTileInterval(_flip, WpTileSize.medium), interval);
    // No controller: scheduled defaults to true.
    await tester.pumpWidget(_host(WpLiveTileScheduler(
      seed: 1,
      child: WpLiveTile(size: WpTileSize.medium, content: _flip),
    )));
    final tile = tester.widget<WpLiveTile>(find.byType(WpLiveTile));
    expect(tile.scheduled, isTrue);
    // The scheduler's first tick, a frame after mount, registers the tile
    // and arms it from 0 s.
    await tester.pump();

    // Nothing moves for just under one interval.
    await tester.pump(interval - const Duration(milliseconds: 100));
    expect(_mountedFaces(tester), [0]);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform,
        Matrix4.identity());

    // Due at about one interval: the flip starts...
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(_flipDuration ~/ 4);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform,
        isNot(Matrix4.identity()));

    // ...and rests on the back face.
    await tester.pump(_flipDuration);
    await tester.pump(const Duration(milliseconds: 1));
    expect(_mountedFaces(tester), [1]);
    expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform,
        Matrix4.identity());

    // Unmount cleanly: no pending scheduler timers.
    await tester.pumpWidget(const SizedBox());
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.id, required this.counts});

  final int id;
  final Map<int, int> counts;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    // Faces on screen only: a cycle tile also builds its next face, hidden
    // (Offstage), so the image loads before the slide; that copy isn't one.
    if (context.findAncestorWidgetOfExactType<Offstage>() != null) return;
    widget.counts[widget.id] = (widget.counts[widget.id] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
