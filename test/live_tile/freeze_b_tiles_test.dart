// Freeze B work in #130: People faces, schedule entry interval and reset,
// and the Start background through WpTile.showsStartBackground.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/people_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/scheduler.dart';
import 'package:wp_pivot_flutter/src/live_tile/start_background.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_tile.dart';

WidgetBuilder _photo(int i) => (context) => ColoredBox(color: Color(0xff000000 + i));

Widget _host(Widget child, {double width = 210, double height = 210}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, height: height, child: child),
      ),
    );

class _ImageProvider extends ImageProvider<_ImageProvider> {
  _ImageProvider(this.image);
  final ui.Image image;

  @override
  Future<_ImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(_ImageProvider key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture<ImageInfo>(ImageInfo(image: image)));
}

void main() {
  group('People mosaic', () {
    for (final photos in [0, 1, 2, 5, 6, 7, 13, 20]) {
      for (final size in [WpTileSize.medium, WpTileSize.wide]) {
        test('$photos photos, ${size.name}: one cell per step, period faceCount', () {
          final content = WpPeopleTileContent(
              photos: [for (var i = 0; i < photos; i++) _photo(i)], seed: 3);
          final m = PeopleMosaic.of(content, size);
          final n = content.faceCount(size);
          List<int?> face(int i) => [for (var c = 0; c < m.cells.length; c++) m.photoAt(c, i)];
          expect(face(n), face(0));
          for (var i = 0; i < n; i++) {
            final a = face(i), b = face(i + 1);
            final changed = [for (var c = 0; c < a.length; c++) if (a[c] != b[c]) c];
            if (photos >= 1) {
              expect(changed, [m.turningCell(i)], reason: 'step $i changes exactly one cell');
            } else {
              expect(changed, isEmpty, reason: 'placeholders only');
            }
          }
          final area = m.cells.fold<double>(0, (s, r) => s + r.width * r.height);
          expect(area, (m.columns * m.rows).toDouble(), reason: 'cells tile the grid');
        });
      }
    }

    testWidgets('a step turns one cell over black, then rests', (tester) async {
      final c = WpLiveTileController();
      final content = WpPeopleTileContent(photos: [for (var i = 0; i < 8; i++) _photo(i)]);
      await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: content, controller: c)));
      expect(c.faceCount, 8);
      c.advance();
      await tester.pump();
      await tester.pump(WpLiveTileMotion.flipDuration.value * 0.25);
      final turning = find.descendant(
          of: find.byKey(const ValueKey<String>('wp-live-tile-people-cell-0')),
          matching: find.byType(Transform));
      expect(turning, findsOneWidget);
      expect(tester.widget<Transform>(find.byKey(WpLiveTile.planeKey)).transform, Matrix4.identity());
      await tester.pumpAndSettle();
      expect((c.faceIndex, c.isAnimating), (1, false));
    });
  });

  group('schedule entry', () {
    WpLiveTileScheduleEntry entry(WidgetTester tester) =>
        tester.state(find.byType(WpLiveTile)) as WpLiveTileScheduleEntry;

    testWidgets('interval follows the content and size', (tester) async {
      final flip = WpFlipTileContent(front: (_, __) => const SizedBox(), back: (_, __) => const SizedBox());
      for (final size in WpTileSize.values) {
        await tester.pumpWidget(_host(WpLiveTile(size: size, content: flip, scheduled: false)));
        expect(entry(tester).interval, wpLiveTileInterval(flip, size));
      }
      expect(entry(tester).interval, WpLiveTileMotion.flipIntervalWide.value);
    });

    testWidgets('reset shows face 0 and completes a motion in progress', (tester) async {
      final c = WpLiveTileController();
      final cycle = WpCycleTileContent(frames: [
        for (var i = 0; i < 3; i++) (_, __) => ColoredBox(color: Color(0xff000000 + i)),
      ]);
      await tester.pumpWidget(_host(WpLiveTile(size: WpTileSize.medium, content: cycle, controller: c)));
      c.jumpTo(1);
      var done = false;
      c.advance().then((_) => done = true);
      await tester.pump(const Duration(milliseconds: 50));
      var notified = 0;
      c.addListener(() => notified++);
      entry(tester).reset();
      await tester.pump();
      expect((done, c.faceIndex, c.isAnimating, notified), (true, 0, false, 1));
      entry(tester).reset();
      expect(notified, 1, reason: 'nothing changed');
    });
  });

  group('Start background', () {
    testWidgets('a tile paints the image part under it, at the parallax rate', (tester) async {
      final image = await tester.runAsync(() => createTestImage(width: 48, height: 96));
      final provider = _ImageProvider(image!);
      final scroll = ScrollController();
      Widget tile({required bool shows}) => SizedBox(
            height: 210,
            child: WpTile(showsStartBackground: shows, color: const Color(0xff112233), child: const SizedBox()),
          );
      await tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 480,
            height: 800,
            child: WpStartBackground(
              image: provider,
              controller: scroll,
              child: ListView(controller: scroll, children: [
                const SizedBox(height: 100),
                tile(shows: true),
                tile(shows: false),
                const SizedBox(height: 2000),
              ]),
            ),
          ),
        ),
      ));
      await tester.pump();
      final surface =
          tester.renderObject<RenderStartBackgroundSurface>(find.byType(WpStartBackgroundSurface));
      // The image is scaled to the background's width (480 x 960) and
      // top-aligned; the tile sits 100 px down.
      expect(surface.imageRect, const Rect.fromLTWH(0, -100, 480, 960));
      scroll.jumpTo(200);
      await tester.pump();
      // The tile moved up 200 px, the image 100 px (parallax 0.5).
      expect(surface.imageRect, const Rect.fromLTWH(0, 0, 480, 960));
      expect(find.byType(WpStartBackgroundSurface), findsOneWidget,
          reason: 'only the tile that asks shows the background');
      final colours = tester.widgetList<Material>(find.descendant(of: find.byType(WpTile), matching: find.byType(Material)));
      expect(colours.map((m) => m.color).toList(), [const Color(0x00000000), const Color(0xff112233)]);
    });

    testWidgets('without a background above, the tile keeps its colour', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.square(
            dimension: 210,
            child: WpTile(showsStartBackground: true, color: const Color(0xff112233), child: const SizedBox()),
          ),
        ),
      ));
      expect(find.byType(WpStartBackgroundSurface), findsNothing);
      expect(tester.widget<Material>(find.descendant(of: find.byType(WpTile), matching: find.byType(Material))).color,
          const Color(0xff112233));
    });
  });
}
