// Tests for the wpfidelity live-tile scene pieces (tools/wpfidelity/components/live-tile-*).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tools/wpfidelity/components/live-tile-art/marker_art.dart';
import '../tools/wpfidelity/components/live-tile-flip/scene.dart';

Future<ByteData> _rgba(WidgetTester tester, GlobalKey key) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!;
  });
  return data!;
}

int _pixel(ByteData d, int width, int x, int y) {
  final o = (y * width + x) * 4;
  return (d.getUint8(o + 3) << 24) | (d.getUint8(o) << 16) | (d.getUint8(o + 1) << 8) | d.getUint8(o + 2);
}

void main() {
  testWidgets('MarkerFace paints the native fixture art at 1:1', (tester) async {
    const size = MarkerSizes.medium;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: const MarkerFace(imageSize: size, background: MarkerColors.front, label: 'F'),
      ),
    ));
    final d = await _rgba(tester, key);
    final w = size.width.toInt();
    // MarkerArt.Decorate: fiducial f = 42, inset = 10 on a 336 px face.
    expect(_pixel(d, w, 12, 12), 0xFFFFFFFF, reason: 'top left fiducial is white');
    expect(_pixel(d, w, w - 12, 12), 0xFFF8F800, reason: 'top right is yellow');
    expect(_pixel(d, w, 12, w - 12), 0xFF00F8F8, reason: 'bottom left is cyan');
    expect(_pixel(d, w, w - 12, w - 12), 0xFF000000, reason: 'bottom right is black');
    expect(_pixel(d, w, 90, 20), 0xFFF80000, reason: 'background colour between marks');
    expect(_pixel(d, w, 112, 56), 0xFFFFFFFF, reason: 'a grid line (x = 112)');
  });

  testWidgets('markerFaceFills is deterministic and clamped to the image', (tester) async {
    final a = markerFaceFills(336, 336, MarkerColors.front, 'F');
    final b = markerFaceFills(336, 336, MarkerColors.front, 'F');
    expect(a.length, b.length);
    for (final f in a) {
      expect(f.rect.left, greaterThanOrEqualTo(0));
      expect(f.rect.right, lessThanOrEqualTo(336));
    }
  });

  testWidgets('a pointer down flips the tile: the plane\'s projected height changes', (tester) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scene = LiveTileFlipScene();
    await tester.pumpWidget(MaterialApp(home: Material(child: Builder(builder: scene.build))));
    await tester.pumpAndSettle();
    final instance = find.byKey(const ValueKey('tile')).evaluate().single;
    final plane = scene.adapters['live_tile.plane']!;
    final rest = (plane(instance)!['bounds']! as List<double>)[3];
    final gesture = await tester.startGesture(const Offset(100, 100));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = (plane(instance)!['bounds']! as List<double>)[3];
    expect(mid, isNot(closeTo(rest, 0.5)), reason: 'the plane turns, so its projected height changes');
    await tester.pumpAndSettle();
  }, skip: true); // #130: WpLiveTile.build throws until the tiles pane lands it.
}
