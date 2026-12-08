// WpLiveTile behaviour (#130). Every tile here has a controller or
// `scheduled: false`: the scheduler (#131) is not implemented on this branch.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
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

  testWidgets('reduced motion crossfades for the recorded duration', (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _flip, controller: c),
        disableAnimations: true));
    var done = false;
    c.advance().then((_) => done = true);
    await tester.pump();
    await tester.pump(WpLiveTileMotion.reducedMotionCrossfade.value * 0.5);
    expect(_mountedFaces(tester), [0, 1]);
    expect(find.byType(FadeTransition), findsNWidgets(2));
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
}
