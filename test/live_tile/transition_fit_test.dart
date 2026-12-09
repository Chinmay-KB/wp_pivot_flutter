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
  group('People turn (fitted to 118 turns of the wide tile at 60 fps)', () {
    final total = WpLiveTileMotion.peopleTurnDuration.value.inMilliseconds;
    double visibleHeight(double ms) {
      final angle =
          WpLiveTileMotion.peopleTurnCurve.value.transform(ms / total) * math.pi;
      return math.cos(angle).abs();
    }

    double edgeOn() {
      var at = 0.0;
      for (var ms = 1.0; ms < total; ms++) {
        if (visibleHeight(ms) < visibleHeight(ms - 1) &&
            visibleHeight(ms) < visibleHeight(ms + 1)) {
          at = ms;
        }
      }
      return at;
    }

    /// Ms from edge-on until the opening cell is [share] of its height.
    double opensTo(double share) {
      for (var ms = edgeOn(); ms < total; ms += 0.5) {
        if (visibleHeight(ms) >= share) return ms - edgeOn();
      }
      return double.infinity;
    }

    test('closes in about 125 ms, then opens over several hundred more', () {
      // The 60 fps frames, 63 clean turns, medians (and 10-90 % spread):
      // 124 ms (119-130) from the first visible change to edge-on; 106 ms
      // (88-111) from 90 % height down to edge-on; then, after edge-on, 10 %
      // open in 16 ms, 50 % in 87 ms, 90 % in 248 ms and within 1.4 % of open
      // in 415 ms (392-447). Frames are 16.7 ms apart; tolerances are the
      // spread, so a landmark may move by about a frame.
      var firstChange = 0.0;
      while (visibleHeight(firstChange) > 0.986) {
        firstChange += 0.5;
      }
      expect(edgeOn() - firstChange, closeTo(124, 12));
      var from90 = edgeOn();
      while (visibleHeight(from90) < 0.9) {
        from90 -= 0.5;
      }
      expect(edgeOn() - from90, closeTo(106, 12));
      expect(opensTo(0.1), closeTo(16, 8));
      expect(opensTo(0.5), closeTo(87, 10));
      expect(opensTo(0.9), closeTo(248, 14));
      expect(opensTo(0.986), closeTo(415, 30));
    });

    test('the opening never overshoots: the height rises monotonically', () {
      var last = 0.0;
      for (var ms = edgeOn() + 5; ms <= total; ms += 5) {
        expect(visibleHeight(ms), greaterThanOrEqualTo(last - 1e-9));
        last = visibleHeight(ms);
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

  group('Cycle slide (fitted to 8 slides of the wide tile at 60 fps)', () {
    final total = WpLiveTileMotion.cycleSlideDuration.value.inMilliseconds;
    double progress(double ms) =>
        WpLiveTileMotion.cycleSlideCurve.value.transform(ms / total);
    double seam(double ms) => 210 * (1 - progress(ms));

    /// First time the slide has covered [share] of the tile, in ms.
    double reaches(double share) {
      for (var ms = 0.0; ms <= total; ms += 0.5) {
        if (progress(ms) >= share) return ms;
      }
      return double.infinity;
    }

    test('the seam passes the landmarks the 60 fps frames give', () {
      // The fit's clock starts before the first moving frame; frames are
      // 16.7 ms apart, so each landmark is good to about half a frame, and
      // held-out slides moved them by 1 ms.
      expect(reaches(0.1), closeTo(11, 8));
      expect(reaches(0.5), closeTo(66, 8));
      expect(reaches(0.9), closeTo(171, 8));
      // "Done": within 4 px of the rest (the frames show it by about 235 ms).
      expect(seam(235), lessThan(4.5));
      expect(seam(total.toDouble()), 0);
    });

    test('the seam only moves up: no overshoot, it never moves back', () {
      expect(seam(0), 210);
      for (var ms = 1.0; ms <= total; ms += 1) {
        expect(seam(ms), lessThanOrEqualTo(seam(ms - 1)));
      }
    });
  });
}
