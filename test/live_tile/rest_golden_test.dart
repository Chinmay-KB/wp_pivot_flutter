// Rest goldens for the live tile templates (#130).
//
// The repo's numeric convention (#88), not PNGs: each template at each size is
// rendered at rest and described as canonical JSON (4 decimals), so the
// golden holds on any platform and on both CI Flutter versions. Motion
// goldens come in Wave 3 (#134).
//
//   flutter test test/live_tile/rest_golden_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

const _golden = 'test/live_tile/goldens/rest.json';

WpTileFaceBuilder _solid(int argb) => (context, size) => ColoredBox(color: Color(argb));

final _contents = <String, WpLiveTileContent>{
  'flip': WpFlipTileContent(front: _solid(0xffff0000), back: _solid(0xff00ff00)),
  'cycle': WpCycleTileContent(frames: [_solid(0xffff0000), _solid(0xff00ff00)]),
  'cycle_small_face': WpCycleTileContent(
      frames: [_solid(0xffff0000), _solid(0xff00ff00)], small: _solid(0xff0000ff)),
  'iconic': WpIconicTileContent(
      icon: _solid(0xffffffff), count: 7, wideLines: const ['one', 'two', 'three']),
  'queue': WpNotificationQueueContent(base: _solid(0xff0000ff), badgeCount: 7, notifications: [
    WpTileNotification(id: 'a', builder: _solid(0xffff0000)),
    WpTileNotification(id: 'b', builder: _solid(0xff00ff00)),
  ]),
  'queue_empty': WpNotificationQueueContent(base: _solid(0xff0000ff)),
  'people': WpPeopleTileContent(seed: 1, photos: [
    for (final argb in [0xffff0000, 0xff00ff00, 0xff0000ff, 0xffffff00, 0xff00ffff])
      (context) => ColoredBox(color: Color(argb)),
  ]),
  'people_empty': WpPeopleTileContent(),
};

/// Contents also recorded on face 1, where they have one.
const _secondFace = {'flip', 'queue', 'people'};

Size _extent(WpTileSize size) => Size(
    size.columnSpan * 99.0 + (size.columnSpan - 1) * 12,
    size.rowSpan * 99.0 + (size.rowSpan - 1) * 12);

Object? _canonical(Object? v) {
  if (v is double) return double.parse(v.toStringAsFixed(4)) + 0.0;
  if (v is int) return v.toDouble();
  if (v is List) return v.map(_canonical).toList();
  if (v is Map) return {for (final e in v.entries) e.key as String: _canonical(e.value)};
  return v;
}

List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height];

Future<Map<String, Object?>> _describe(
    WidgetTester tester, WpLiveTileContent content, WpTileSize size, int face) async {
  final extent = _extent(size);
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: WpPhoneTheme(
      data: const WpPhoneThemeData.dark(),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: extent.width,
          height: extent.height,
          child: WpLiveTile(
              key: UniqueKey(),
              size: size,
              content: content,
              controller: WpLiveTileController(initialFace: face)),
        ),
      ),
    ),
  ));
  final plane = find.byKey(WpLiveTile.planeKey);
  final faces = <Object?>[];
  for (var i = 0; i < 9; i++) {
    final face = find.byKey(WpLiveTile.faceKey(i));
    if (face.evaluate().isEmpty) continue;
    final filters = find.descendant(of: face, matching: find.byType(ColorFiltered));
    final colours = find.descendant(of: face, matching: find.byType(ColoredBox));
    faces.add({
      'index': i,
      'rect': _rect(tester.getRect(face)),
      'colors': [
        for (final e in colours.evaluate())
          // toARGB32, the replacement, is newer than Flutter 3.22.
          // ignore: deprecated_member_use
          (e.widget as ColoredBox).color.value.toRadixString(16),
      ],
      'color_filters': filters.evaluate().length,
    });
  }
  final badge = find.byKey(const ValueKey<String>('wp-live-tile-badge'));
  final count = find.byKey(const ValueKey<String>('wp-live-tile-count'));
  final texts = find.descendant(of: plane, matching: find.byType(Text));
  return {
    'tile': [extent.width, extent.height],
    'plane_transform': tester.widget<Transform>(plane).transform.storage.toList(),
    'faces': faces,
    if (badge.evaluate().isNotEmpty) 'badge': _rect(tester.getRect(badge)),
    if (count.evaluate().isNotEmpty) 'count_origin': [
      tester.getTopLeft(count).dx,
      tester.getTopLeft(count).dy,
    ],
    'texts': [for (final e in texts.evaluate()) (e.widget as Text).data],
  };
}

void main() {
  testWidgets('every template rests as recorded at every size', (tester) async {
    final actual = <String, Object?>{};
    for (final entry in _contents.entries) {
      for (final size in WpTileSize.values) {
        actual['${entry.key}.${size.name}'] =
            _canonical(await _describe(tester, entry.value, size, 0));
        if (_secondFace.contains(entry.key) && entry.value.faceCount(size) > 1) {
          actual['${entry.key}.${size.name}.face1'] =
              _canonical(await _describe(tester, entry.value, size, 1));
        }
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
