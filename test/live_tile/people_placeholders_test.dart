// People placeholders and photo placement, from the WP8.1 wide tile
// (research/live-tiles/people-wide-and-transitions.md).
// The channel getters are deprecated in new Flutter and the only ones in 3.22.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/people_tile.dart';
import 'package:wp_pivot_flutter/src/live_tile/start_background.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_phone_theme.dart';

WidgetBuilder _photo(int i) => (context) => ColoredBox(color: Color(0xff101010 + i));

WpPeopleTileContent _people(int seed, int photos) =>
    WpPeopleTileContent(seed: seed, photos: [for (var i = 0; i < photos; i++) _photo(i)]);

void main() {
  const accent = Color(0xff3e65ff);

  testWidgets('the tints are exactly the measured accent, 6e8bff and 9eb2ff',
      (tester) async {
    // A tile of placeholders only; the cells' colours are read back.
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: WpPhoneTheme(
        data: const WpPhoneThemeData(accentColor: accent),
        child: SizedBox(
          width: 432,
          height: 210,
          child: WpLiveTile(size: WpTileSize.wide, content: WpPeopleTileContent()),
        ),
      ),
    ));
    final colours = {
      for (final box in tester.widgetList<ColoredBox>(find.descendant(
          of: find.byType(WpLiveTile), matching: find.byType(ColoredBox))))
        box.color.value
    };
    expect(colours, {0xff3e65ff, 0xff6e8bff, 0xff9eb2ff});
  });

  group('placeholder tints', () {
    test('all three levels are used, about equally, and rows are mixed', () {
      final histogram = [0, 0, 0];
      var flatRows = 0, rows = 0;
      for (var seed = 0; seed < 60; seed++) {
        final m = PeopleMosaic.of(WpPeopleTileContent(seed: seed), WpTileSize.wide);
        for (var r = 0; r < m.rows; r++) {
          final levels = <int>{};
          for (var c = 0; c < m.cells.length; c++) {
            if (m.cells[c].top.round() == r && m.cells[c].height == 1) {
              final level = m.placeholderTint(c, 0);
              histogram[level]++;
              levels.add(level);
            }
          }
          rows++;
          if (levels.length < 2) flatRows++;
        }
      }
      final total = histogram.reduce((a, b) => a + b);
      for (final n in histogram) {
        expect(n / total, inInclusiveRange(0.25, 0.42));
      }
      expect(flatRows / rows, lessThan(0.15));
    });

    test('a cell keeps its tint until it turns; the loop closes', () {
      final m = PeopleMosaic.of(WpPeopleTileContent(seed: 2), WpTileSize.wide);
      final turning = m.turningCell(0);
      for (var c = 0; c < m.cells.length; c++) {
        if (c != turning) expect(m.placeholderTint(c, 1), m.placeholderTint(c, 0));
        expect(m.placeholderTint(c, m.faceCount), m.placeholderTint(c, 0));
      }
    });

    test('the tints do not depend on the platform integer width', () {
      // Intermediate products stay below 2^53, so the web agrees. A huge or
      // negative seed must not break that.
      for (final seed in [-1, -1 << 40, 1 << 52, 0x7fffffffffffffff]) {
        final m = PeopleMosaic.of(WpPeopleTileContent(seed: seed), WpTileSize.wide);
        for (var c = 0; c < m.cells.length; c++) {
          expect(m.placeholderTint(c, 0), inInclusiveRange(0, 2));
        }
      }
    });

    testWidgets('on a Start-background tile placeholders stay clear', (tester) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: WpPhoneTheme(
          data: const WpPhoneThemeData(accentColor: accent),
          child: WpStartBackgroundTileMarker(
            child: SizedBox(
              width: 432,
              height: 210,
              child: WpLiveTile(size: WpTileSize.wide, content: WpPeopleTileContent()),
            ),
          ),
        ),
      ));
      final boxes = tester.widgetList<ColoredBox>(find.descendant(
          of: find.byKey(const ValueKey<String>('wp-live-tile-people-cell-0')),
          matching: find.byType(ColoredBox)));
      expect(boxes, isNotEmpty);
      expect(boxes.every((b) => b.color == const Color(0x00000000)), isTrue);
    });
  });

  group('photo placement', () {
    // Seen on the wide tile with nine contacts: photos among placeholders
    // (TTPTPP / TTPTTP / PTTTPP), not a block in reading order.
    for (final photos in [3, 9]) {
      test('$photos photos are scattered, not a run in reading order', () {
        for (var seed = 0; seed < 40; seed++) {
          final m = PeopleMosaic.of(_people(seed, photos), WpTileSize.wide);
          final shown = [
            for (var c = 0; c < m.cells.length; c++)
              if (m.photoAt(c, 0) != null) c
          ];
          expect(shown, hasLength(photos), reason: 'seed $seed');
          // Reading order puts the photos in the first cells of the list.
          expect(shown, isNot(List<int>.generate(photos, (i) => i)),
              reason: 'seed $seed: a contiguous run');
        }
        // Nine photos in 15 cells: the bottom row has one in every layout.
        if (photos == 9) {
          for (var seed = 0; seed < 40; seed++) {
            final m = PeopleMosaic.of(_people(seed, photos), WpTileSize.wide);
            expect(
              [
                for (var c = 0; c < m.cells.length; c++)
                  if (m.cells[c].top + m.cells[c].height == m.rows && m.photoAt(c, 0) != null) c
              ],
              isNotEmpty,
              reason: 'seed $seed: the bottom row is all placeholders',
            );
          }
        }
      });
    }

    test('no photo shows twice on a face', () {
      for (var seed = 0; seed < 20; seed++) {
        for (final photos in [1, 3, 9, 14, 15, 20]) {
          final m = PeopleMosaic.of(_people(seed, photos), WpTileSize.wide);
          for (var f = 0; f < m.faceCount; f++) {
            final shown = [
              for (var c = 0; c < m.cells.length; c++)
                if (m.photoAt(c, f) != null) m.photoAt(c, f)
            ];
            expect(shown.toSet(), hasLength(shown.length), reason: 'seed $seed, $photos photos, face $f');
          }
        }
      }
    });
  });
}
