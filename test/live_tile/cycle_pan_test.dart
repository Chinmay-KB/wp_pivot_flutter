// The cycle pan (#130): geometry against spike S0 (#126), behaviour, and a
// numeric golden of the frame's rect (and its dimming) at rest and mid-pan
// at every size.
//
//   flutter test test/live_tile/cycle_pan_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/cycle_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';

const _golden = 'test/live_tile/goldens/cycle_pan.json';

/// The S0 fixture's cycle images: 691×336.
const _ratio = 691 / 336;

WpTileFaceBuilder _solid(int argb) => (context, size) => ColoredBox(color: Color(argb));

final _content = WpCycleTileContent(
  frames: [_solid(0xffff0000), _solid(0xff00ff00)],
  frameAspectRatio: _ratio,
);

final _pan = WpLiveTileMotion.cyclePanDuration.value;
final _slide = WpLiveTileMotion.cycleSlideDuration.value;
const _ms = Duration(milliseconds: 1);

Size _extent(WpTileSize size) => Size(
    size.columnSpan * 99.0 + (size.columnSpan - 1) * 12,
    size.rowSpan * 99.0 + (size.rowSpan - 1) * 12);

Widget _host(Widget tile, {WpTileSize size = WpTileSize.medium, bool disableAnimations = false}) {
  final extent = _extent(size);
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: extent.width, height: extent.height, child: tile),
      ),
    ),
  );
}

/// Frame rects, relative to the tile, by face index.
Map<int, Rect> _frames(WidgetTester tester) {
  final tile = tester.getTopLeft(find.byType(WpLiveTile));
  return {
    for (var i = 0; i < 9; i++)
      if (find.byKey(WpLiveTile.faceKey(i)).evaluate().isNotEmpty)
        i: tester
            .getRect(find.descendant(
                of: find.byKey(WpLiveTile.faceKey(i)),
                matching: find.byKey(CycleTileTemplate.frameKey)))
            .shift(-tile),
  };
}

void _expectRect(Rect actual, Rect expected) {
  for (final (a, e) in [
    (actual.left, expected.left),
    (actual.top, expected.top),
    (actual.width, expected.width),
    (actual.height, expected.height),
  ]) {
    expect(a, moreOrLessEquals(e, epsilon: 1e-6), reason: '$actual vs $expected');
  }
}

Object? _canonical(Object? v) {
  if (v is double) return double.parse(v.toStringAsFixed(4)) + 0.0;
  if (v is int) return v.toDouble();
  if (v is List) return v.map(_canonical).toList();
  if (v is Map) return {for (final e in v.entries) e.key as String: _canonical(e.value)};
  return v;
}

void main() {
  test('reproduces S0: a 691x336 image on a 210 px medium tile', () {
    // S0 (#126): drawn 315 px tall, its top from 15.5 px above the tile to
    // 90.5 px above (lines tracked to about 0.5 px).
    const tile = Size(210, 210);
    final start = CyclePanFrame.frameRect(tile, _ratio, 0);
    final end = CyclePanFrame.frameRect(tile, _ratio, 1);
    expect(start.height, 315);
    expect(start.width, closeTo(691 * 0.9375, 1e-9));
    expect(start.center.dx, 105, reason: 'horizontally centred');
    expect(start.top, closeTo(-15.5, 0.6));
    expect(end.top, closeTo(-90.5, 0.6));
    expect(end.size, start.size);
  });

  test('covers the tile at any ratio and size', () {
    for (final ratio in [0.2, 0.5, 1.0, _ratio, 5.0]) {
      for (final tile in [const Size(99, 99), const Size(210, 210), const Size(210, 99)]) {
        for (final t in [0.0, 0.5, 1.0]) {
          final r = CyclePanFrame.frameRect(tile, ratio, t);
          expect(r.width / r.height, closeTo(ratio, 1e-9));
          expect(r.left <= 0 && r.right >= tile.width, isTrue, reason: '$ratio $tile $t');
          expect(r.top <= 0 && r.bottom >= tile.height, isTrue, reason: '$ratio $tile $t');
        }
      }
    }
  });

  testWidgets('pans once over cyclePanDuration, then holds', (tester) async {
    await tester.pumpWidget(_host(WpLiveTile(
        size: WpTileSize.medium, content: _content, controller: WpLiveTileController())));
    await tester.pump(); // the pan's first tick
    final tile = _extent(WpTileSize.medium);
    _expectRect(_frames(tester)[0]!, CyclePanFrame.frameRect(tile, _ratio, 0));

    await tester.pump(_pan ~/ 2);
    final mid = _frames(tester)[0]!;
    _expectRect(mid, CyclePanFrame.frameRect(tile, _ratio, 0.5));
    expect(mid.top, lessThan(CyclePanFrame.frameRect(tile, _ratio, 0).top),
        reason: 'the image moves up inside the tile');

    await tester.pump(_pan ~/ 2 + _ms);
    _expectRect(_frames(tester)[0]!, CyclePanFrame.frameRect(tile, _ratio, 1));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'done: no frames');
    await tester.pump(const Duration(seconds: 20));
    _expectRect(_frames(tester)[0]!, CyclePanFrame.frameRect(tile, _ratio, 1));
  });

  testWidgets('the incoming image starts its pan with the slide; the old one keeps its place',
      (tester) async {
    final c = WpLiveTileController();
    await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: _content, controller: c)));
    await tester.pump();
    await tester.pump(_pan + _ms); // face 0 has finished panning
    final tile = _extent(WpTileSize.medium);
    final end = CyclePanFrame.frameRect(tile, _ratio, 1);
    final start = CyclePanFrame.frameRect(tile, _ratio, 0);

    final done = c.advance();
    await tester.pump(); // the slide's first frame mounts face 1
    var frames = _frames(tester);
    expect(frames.keys, [0, 1]);
    _expectRect(frames[0]!, end);
    _expectRect(frames[1]!, start.shift(Offset(0, tile.height)));

    await tester.pump(_slide ~/ 2);
    frames = _frames(tester);
    final slid = frames[0]!.top - end.top;
    expect(slid, lessThan(0), reason: 'the old image is pushed up');
    final panned = CyclePanFrame.frameRect(tile, _ratio, (_slide ~/ 2).inMicroseconds / _pan.inMicroseconds);
    _expectRect(frames[1]!, panned.shift(Offset(0, tile.height + slid)));

    await tester.pump(_slide ~/ 2 + _ms);
    await done;
    expect(_frames(tester).keys, [1]);
    expect(c.faceIndex, 1);
    await tester.pump(_pan);
    _expectRect(_frames(tester)[1]!, end);
  });

  testWidgets('reduced motion holds the frame at the pan\'s start', (tester) async {
    await tester.pumpWidget(_host(
        WpLiveTile(size: WpTileSize.medium, content: _content, controller: WpLiveTileController()),
        disableAnimations: true));
    await tester.pump();
    await tester.pump(_pan * 2);
    _expectRect(_frames(tester)[0]!, CyclePanFrame.frameRect(_extent(WpTileSize.medium), _ratio, 0));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('without frameAspectRatio a frame fills the tile and does not pan', (tester) async {
    await tester.pumpWidget(_host(WpLiveTile(
        size: WpTileSize.medium,
        content: WpCycleTileContent(frames: [_solid(0xffff0000), _solid(0xff00ff00)]),
        controller: WpLiveTileController())));
    await tester.pump();
    expect(find.byType(CyclePanFrame), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the small face does not pan', (tester) async {
    await tester.pumpWidget(_host(
        WpLiveTile(
            size: WpTileSize.small,
            content: WpCycleTileContent(
                frames: [_solid(0xffff0000)], small: _solid(0xff0000ff), frameAspectRatio: _ratio),
            controller: WpLiveTileController()),
        size: WpTileSize.small));
    expect(find.byType(CyclePanFrame), findsNothing);
  });

  testWidgets('the frame rect at rest and mid-pan is as recorded at every size', (tester) async {
    const at = [0, 1000, 2150, 4300, 6450, 8600, 20000];
    final actual = <String, Object?>{};
    for (final size in WpTileSize.values) {
      await tester.pumpWidget(_host(
          WpLiveTile(key: UniqueKey(), size: size, content: _content, controller: WpLiveTileController()),
          size: size));
      await tester.pump();
      var elapsed = 0;
      for (final ms in at) {
        await tester.pump(Duration(milliseconds: ms - elapsed));
        elapsed = ms;
        final r = _frames(tester)[0]!;
        actual['${size.name}.t$ms'] = _canonical({
          'tile': [_extent(size).width, _extent(size).height],
          'frame': [r.left, r.top, r.width, r.height],
          // cycleFrameBrightness: the panning frame is still dimmed.
          'color_filters': find
              .descendant(of: find.byKey(WpLiveTile.faceKey(0)), matching: find.byType(ColorFiltered))
              .evaluate()
              .length,
        });
      }
    }
    final file = File(_golden);
    if (autoUpdateGoldenFiles) {
      file
        ..createSync(recursive: true)
        ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(actual)}\n');
      return;
    }
    expect(file.existsSync(), isTrue, reason: 'Record with --update-goldens.');
    final expected = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    for (final key in {...expected.keys, ...actual.keys}) {
      expect(actual[key], _canonical(expected[key]), reason: key);
    }
  });
}
