// The Cycle slide pushes the old image out with the new one right behind it:
// native has no gap (live_tiles_photos_wide-01, 187 frames over 14 slides,
// research/live-tiles/people-wide-and-transitions.md). So the incoming image
// has to be decoded when the slide starts, not started then.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';

const _tile = Size(210, 210);

/// Encoded PNGs, one flat colour each, made outside the fake clock.
Future<List<MemoryImage>> _images(WidgetTester tester, int count) async {
  final images = <MemoryImage>[];
  await tester.runAsync(() async {
    for (var i = 0; i < count; i++) {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 8, 4),
          Paint()..color = Color(0xff202020 + i * 0x303030));
      final image = await recorder.endRecording().toImage(8, 4);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      images.add(MemoryImage(bytes!.buffer.asUint8List()));
    }
  });
  return images;
}

/// Lets real decoding finish (it runs outside the fake clock).
Future<void> _decode(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  await tester.pump();
}

Widget _host(Widget tile) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: _tile.width, height: _tile.height, child: tile),
      ),
    );

WpTileFaceBuilder _frame(ImageProvider image) =>
    (context, size) => Image(image: image, fit: BoxFit.fill);

/// Whether face [i] has a decoded image in it right now.
bool _decoded(WidgetTester tester, int i) {
  final raws = tester.widgetList<RawImage>(find.descendant(
      of: find.byKey(WpLiveTile.faceKey(i)), matching: find.byType(RawImage)));
  return raws.isNotEmpty && raws.every((r) => r.image != null);
}

void main() {
  testWidgets('every slide frame has the new image right behind the old one',
      (tester) async {
    final images = await _images(tester, 3);
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(
      size: WpTileSize.medium,
      content: WpCycleTileContent(frames: [for (final i in images) _frame(i)]),
      controller: c,
    )));
    await _decode(tester); // the hold before the slide

    final log = <String>[];
    c.advance();
    final slide = WpLiveTileMotion.cycleSlideDuration.value.inMilliseconds;
    for (var ms = 0; ms < slide - 16; ms += 16) {
      await tester.pump(ms == 0 ? Duration.zero : const Duration(milliseconds: 16));
      final old = tester.getRect(find.byKey(WpLiveTile.faceKey(0)));
      final next = tester.getRect(find.byKey(WpLiveTile.faceKey(1)));
      log.add('$ms ms: old bottom ${old.bottom.toStringAsFixed(1)} '
          'next top ${next.top.toStringAsFixed(1)} decoded ${_decoded(tester, 1)}');
      expect(_decoded(tester, 0), isTrue, reason: '${log.last}: the old image stays');
      expect(_decoded(tester, 1), isTrue, reason: '${log.last}: the new image is there');
      expect((next.top - old.bottom).abs(), lessThan(0.01),
          reason: '${log.last}: no gap, no overlap');
    }
  });

  testWidgets('the next face is built hidden while the tile rests, and is no face',
      (tester) async {
    final built = <int>[];
    WpTileFaceBuilder frame(int i) => (context, size) {
          built.add(i);
          return ColoredBox(color: Color(0xff101010 + i));
        };
    final c = WpLiveTileController();
    Widget tile(WpLiveTileContent content) => _host(
        WpLiveTile(size: WpTileSize.medium, content: content, controller: c));
    await tester.pumpWidget(tile(WpCycleTileContent(frames: [frame(0), frame(1), frame(2)])));
    expect(built.toSet(), {0, 1}, reason: 'face 0 shown, face 1 warming');
    expect(find.byKey(WpLiveTile.faceKey(0)), findsOneWidget);
    expect(find.byKey(WpLiveTile.faceKey(1)), findsNothing, reason: 'warming is not a face');
    expect(find.byType(Offstage).evaluate().any((e) => (e.widget as Offstage).offstage), isTrue);

    // It follows the face: jumpTo, and wrapping round.
    built.clear();
    c.jumpTo(2);
    await tester.pump();
    expect(built.toSet(), containsAll(<int>[2, 0]), reason: 'face 2 shown, face 0 warming');

    // One face has nothing to slide to; a flip tile has no slide.
    built.clear();
    await tester.pumpWidget(tile(WpCycleTileContent(frames: [frame(0)])));
    expect(built.toSet(), {0});
    built.clear();
    await tester.pumpWidget(tile(WpFlipTileContent(front: frame(0), back: frame(1))));
    expect(built.toSet(), {0});
  });

  testWidgets('the warming copy runs no pan of its own', (tester) async {
    const ratio = 691 / 336;
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(
      size: WpTileSize.medium,
      content: WpCycleTileContent(
        frames: [
          (context, size) => const ColoredBox(color: Color(0xff101010)),
          (context, size) => const ColoredBox(color: Color(0xff202020)),
        ],
        frameAspectRatio: ratio,
      ),
      controller: c,
    )));
    await tester.pump(const Duration(seconds: 30)); // face 0's pan ends
    // Only face 0's pan ran; face 1's copy never started one, so the slide
    // that brings face 1 in starts its pan then (cycle_pan_test.dart).
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the slide after a slide is just as ready', (tester) async {
    final images = await _images(tester, 3);
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(
      size: WpTileSize.medium,
      content: WpCycleTileContent(frames: [for (final i in images) _frame(i)]),
      controller: c,
    )));
    for (var slide = 0; slide < 4; slide++) {
      await _decode(tester);
      final next = (c.faceIndex + 1) % 3;
      c.advance();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_decoded(tester, next), isTrue, reason: 'slide $slide to face $next');
      await tester.pump(const Duration(seconds: 2));
    }
  });
}
