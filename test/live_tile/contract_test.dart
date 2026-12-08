// Freeze A contract (#123): the data types are real; widget behaviour is
// implemented in #130 and #131.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/scheduler.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_tile_grid.dart';

Widget _face(BuildContext context, WpTileSize size) => const SizedBox();
Widget _other(BuildContext context, WpTileSize size) => const SizedBox();

class _Binding implements WpLiveTileControllerBinding {
  @override
  int faceIndex = 0;
  @override
  int faceCount = 3;
  @override
  bool isAnimating = false;
  int advances = 0;
  @override
  Future<void> advance() async => advances++;
  @override
  void jumpTo(int index) => faceIndex = index;
}

void main() {
  test('tile sizes span the measured grid cells', () {
    expect([for (final s in WpTileSize.values) (s.columnSpan, s.rowSpan)],
        [(1, 1), (2, 2), (4, 2)]);
  });

  group('content', () {
    test('cycle holds 1 to 9 frames and is immutable', () {
      expect(() => WpCycleTileContent(frames: const []), throwsAssertionError);
      expect(() => WpCycleTileContent(frames: List.filled(10, _face)),
          throwsAssertionError);
      final frames = List<WpTileFaceBuilder>.filled(9, _face, growable: true);
      final cycle = WpCycleTileContent(frames: frames);
      frames.add(_face);
      expect(cycle.frames, hasLength(9));
      expect(() => cycle.frames.add(_face), throwsUnsupportedError);
    });

    test('face counts per template and size', () {
      expect(const WpFlipTileContent(front: _face).faceCount(WpTileSize.wide), 1);
      expect(const WpFlipTileContent(front: _face, back: _other).faceCount(WpTileSize.medium), 2);
      expect(const WpFlipTileContent(front: _face, back: _other).faceCount(WpTileSize.small), 1);
      final cycle = WpCycleTileContent(frames: [_face, _other, _face]);
      expect((cycle.faceCount(WpTileSize.wide), cycle.faceCount(WpTileSize.small)), (3, 1));
      final queue = WpNotificationQueueContent(base: _face, notifications: [
        WpTileNotification(id: 1, builder: _face),
        WpTileNotification(id: 2, builder: _other),
      ]);
      expect((queue.faceCount(WpTileSize.medium), queue.faceCount(WpTileSize.small)), (2, 1));
      expect(WpNotificationQueueContent(base: _face).faceCount(WpTileSize.wide), 1);
    });

    test('iconic counts are clamped for display, not rejected', () {
      final iconic = WpIconicTileContent(icon: _face, count: 250);
      expect((iconic.count, iconic.displayedCount), (250, 99));
      expect(() => WpIconicTileContent(icon: _face, wideLines: const ['a', 'b', 'c', 'd']),
          throwsAssertionError);
      expect(() => WpNotificationQueueContent(
              base: _face,
              notifications: List.generate(6, (i) => WpTileNotification(id: i, builder: _face))),
          throwsAssertionError);
    });

    test('contents compare by value; notifications by id and builder', () {
      expect(WpIconicTileContent(icon: _face, count: 2, wideLines: const ['a']),
          WpIconicTileContent(icon: _face, count: 2, wideLines: const ['a']));
      expect(WpIconicTileContent(icon: _face, count: 2) == WpIconicTileContent(icon: _face, count: 3),
          isFalse);
      expect(const WpTileNotification(id: 'm1', builder: _face),
          const WpTileNotification(id: 'm1', builder: _face));
      expect(WpCycleTileContent(frames: [_face, _other]),
          WpCycleTileContent(frames: [_face, _other]));
    });
  });

  group('controller', () {
    test('detached: no faces, advance completes, jumpTo is remembered', () async {
      final c = WpLiveTileController(initialFace: 1);
      var notified = 0;
      c.addListener(() => notified++);
      expect((c.isAttached, c.faceCount, c.isAnimating, c.faceIndex), (false, 0, false, 1));
      await c.advance();
      c.jumpTo(1);
      c.jumpTo(2);
      expect((c.faceIndex, c.initialFace, notified), (2, 2, 1));
    });

    test('attached: forwards to the tile, one tile at a time', () async {
      final c = WpLiveTileController();
      final b = _Binding();
      c.attach(b);
      await c.advance();
      c.jumpTo(2);
      expect((b.advances, b.faceIndex, c.faceIndex, c.faceCount), (1, 2, 2, 3));
      expect(() => c.jumpTo(3), throwsAssertionError);
      expect(() => c.attach(_Binding()), throwsAssertionError);
      c.detach(b);
      expect((c.isAttached, c.faceIndex), (false, 2));
    });
  });

  group('scheduler and constants', () {
    test('policy defaults equal the provisional constants', () {
      const literal = WpLiveTileSchedulerPolicy();
      final recorded = WpLiveTileSchedulerPolicy.defaults;
      expect((literal.jitter, literal.maxConcurrent, literal.idleStopAfter),
          (recorded.jitter, recorded.maxConcurrent, recorded.idleStopAfter));
      expect(literal.jitter, WpLiveTileMotion.schedulerJitter.value);
      expect(literal.idleStopAfter, isNull, reason: 'the Lumia is unchecked');
    });

    test('each template waits its own interval', () {
      const flip = WpFlipTileContent(front: _face, back: _other);
      expect(wpLiveTileInterval(flip, WpTileSize.medium), WpLiveTileMotion.flipIntervalMedium.value);
      expect(wpLiveTileInterval(flip, WpTileSize.wide), WpLiveTileMotion.flipIntervalWide.value);
      expect(wpLiveTileInterval(flip, WpTileSize.small), isNull);
      expect(wpLiveTileInterval(WpIconicTileContent(icon: _face), WpTileSize.medium), isNull);
      expect(wpLiveTileInterval(WpCycleTileContent(frames: [_face]), WpTileSize.medium),
          WpLiveTileMotion.cycleInterval.value);
      expect(wpLiveTileInterval(WpNotificationQueueContent(base: _face), WpTileSize.wide),
          WpLiveTileMotion.queueInterval.value);
      expect(wpLiveTileInterval(WpPeopleTileContent(), WpTileSize.medium),
          WpLiveTileMotion.peopleCellInterval.value);
    });

    test('only showing Start again resets tiles', () {
      expect([for (final r in WpLiveTilePauseReason.values) if (r.resetsOnResume) r],
          [WpLiveTilePauseReason.offStart, WpLiveTilePauseReason.inactive]);
    });

    test('every constant is named uniquely and says what it rests on', () {
      final names = WpLiveTileMotion.all.map((v) => v.name).toList();
      expect(names.toSet(), hasLength(names.length));
      for (final value in WpLiveTileMotion.all) {
        expect(value.source.trim(), isNotEmpty, reason: value.name);
      }
    });
  });

  test('scene keys are stable', () {
    expect(WpLiveTile.planeKey, const ValueKey<String>('wp-live-tile-plane'));
    expect(WpLiveTile.faceKey(2), const ValueKey<String>('wp-live-tile-face-2'));
  });

  test('a scheduled default follows the controller', () {
    final c = WpLiveTileController();
    const content = WpFlipTileContent(front: _face);
    expect(const WpLiveTile(size: WpTileSize.medium, content: content).scheduled, isTrue);
    expect(WpLiveTile(size: WpTileSize.medium, content: content, controller: c).scheduled, isFalse);
    expect(WpLiveTile(size: WpTileSize.medium, content: content, controller: c, scheduled: true)
        .scheduled, isTrue);
  });

  test('a sized placement spans its size', () {
    final p = WpTilePlacement.sized(child: const SizedBox(), row: 0, column: 0, size: WpTileSize.wide);
    expect((p.columnSpan, p.rowSpan), (4, 2));
  });

  testWidgets('a placement key keeps a tile state across reordering', (tester) async {
    Widget grid(List<String> order) => Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 480,
            child: WpTileGrid(placements: [
              for (var i = 0; i < order.length; i++)
                WpTilePlacement(
                  key: ValueKey(order[i]),
                  row: 0,
                  column: i,
                  child: _Counter(label: order[i]),
                ),
            ]),
          ),
        );
    await tester.pumpWidget(grid(['a', 'b']));
    await tester.tap(find.text('a 0'));
    await tester.pump();
    await tester.pumpWidget(grid(['b', 'a']));
    expect(find.text('a 1'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter({required this.label});
  final String label;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => taps++),
        child: Text('${widget.label} $taps'),
      );
}
