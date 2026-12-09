// The People cell turn and the Cycle slide, fitted to WP8.1 emulator captures
// (research/live-tiles/people-wide-and-transitions.md).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/people_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';

// Never black: black is the plate behind a turning cell.
Color _colour(int i) => Color(0xff101010 + i);
WidgetBuilder _photo(int i) => (context) => ColoredBox(color: _colour(i));

void main() {
  group('People turn (fitted to 87 turns of the wide tile)', () {
    double visibleHeight(double ms) {
      final t = ms / WpLiveTileMotion.peopleTurnDuration.value.inMilliseconds;
      final angle = WpLiveTileMotion.peopleTurnCurve.value.transform(t) * math.pi;
      return math.cos(angle).abs();
    }

    double edgeOn() {
      var at = 0.0;
      for (var ms = 1.0; ms < 700; ms++) {
        if (visibleHeight(ms) < visibleHeight(ms - 1) &&
            visibleHeight(ms) < visibleHeight(ms + 1)) {
          at = ms;
        }
      }
      return at;
    }

    test('closes in about 135 ms, then opens over several hundred more', () {
      expect(edgeOn(), closeTo(135, 5));
      // The opening tail as seen in the frames (70 px cell): about 31 px
      // (0.45) at +60 ms from edge-on, 49 px (0.70) at +120 ms and 64 px
      // (0.92) at +240 ms.
      expect(visibleHeight(edgeOn() + 60), closeTo(0.45, 0.1));
      expect(visibleHeight(edgeOn() + 120), closeTo(0.70, 0.08));
      expect(visibleHeight(edgeOn() + 240), closeTo(0.92, 0.06));
      expect(visibleHeight(edgeOn() + 400), greaterThan(0.97));
    });

    test('the opening never overshoots: the height rises monotonically', () {
      var last = 0.0;
      for (var ms = 140; ms <= 800; ms += 5) {
        expect(visibleHeight(ms.toDouble()), greaterThanOrEqualTo(last - 1e-9));
        last = visibleHeight(ms.toDouble());
      }
    });

    testWidgets('the cell shows its old photo until edge-on, then the new one',
        (tester) async {
      final content = WpPeopleTileContent(photos: [for (var i = 0; i < 8; i++) _photo(i)]);
      final mosaic = PeopleMosaic.of(content, WpTileSize.medium);
      final cell = mosaic.turningCell(0);
      final from = _colour(mosaic.photoAt(cell, 0)!);
      final to = _colour(mosaic.photoAt(cell, 1)!);
      final c = WpLiveTileController();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 210,
          height: 210,
          child: WpLiveTile(size: WpTileSize.medium, content: content, controller: c),
        ),
      ));
      c.advance();
      await tester.pump();
      final cellFinder = find.byKey(ValueKey<String>('wp-live-tile-people-cell-$cell'));
      Finder colour(Color color) => find.descendant(
          of: cellFinder,
          matching: find.byWidgetPredicate((w) => w is ColoredBox && w.color == color));
      await tester.pump(Duration(milliseconds: (edgeOn() - 30).round()));
      expect(colour(from), findsOneWidget);
      expect(colour(to), findsNothing);
      await tester.pump(const Duration(milliseconds: 60)); // past edge-on
      expect(colour(to), findsOneWidget);
      expect(colour(from), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('Cycle slide (fitted to 14 slides of the wide tile)', () {
    double seam(double ms) {
      final t = ms / WpLiveTileMotion.cycleSlideDuration.value.inMilliseconds;
      return 210 * (1 - WpLiveTileMotion.cycleSlideCurve.value.transform(t));
    }

    test('the seam moves up fast, then settles, and never moves back', () {
      // Measured seam positions at about 65 ms steps from an unknown phase:
      // 170, 82, 46, 26, 16, 8, 4, 2 px.
      expect(seam(0), 210);
      expect(seam(150), closeTo(46, 25));
      expect(seam(300), closeTo(16, 12));
      expect(seam(480), lessThan(5));
      expect(seam(650), 0);
      for (var ms = 5.0; ms <= 650; ms += 5) {
        expect(seam(ms), lessThan(seam(ms - 5)));
      }
    });
  });
}
