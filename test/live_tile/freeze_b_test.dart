// Freeze B contract (#142): data types and pure helpers are real; widget
// behaviour is implemented in #130, #131 and #132.
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/live_tile/start_background.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/start_edit/edit_scope.dart';
import 'package:wp_pivot_flutter/src/start_edit/reflow.dart';

Widget _photo(BuildContext context) => const SizedBox();
Widget _other(BuildContext context) => const SizedBox();

void main() {
  group('People', () {
    test('a step turns one cell; placeholders still move', () {
      expect(WpPeopleTileContent().faceCount(WpTileSize.medium), 2);
      expect(WpPeopleTileContent(photos: [_photo, _other, _photo]).faceCount(WpTileSize.wide), 3);
      expect(WpPeopleTileContent(photos: [_photo, _other]).faceCount(WpTileSize.small), 1);
    });

    test('is immutable and compares by value', () {
      final photos = <WidgetBuilder>[_photo];
      final people = WpPeopleTileContent(photos: photos, seed: 3);
      photos.add(_other);
      expect(people.photos, hasLength(1));
      expect(() => people.photos.add(_other), throwsUnsupportedError);
      expect(people, WpPeopleTileContent(photos: [_photo], seed: 3));
      expect(people == WpPeopleTileContent(photos: [_photo], seed: 4), isFalse);
    });
  });

  group('edit scope', () {
    test('lift, drag, drop and an empty selection', () {
      final c = WpStartEditController()..enter(const ValueKey('a'));
      c.beginDrag();
      expect(c.dragging, const ValueKey('a'));
      c.endDrag();
      expect((c.isEditing, c.selected, c.dragging), (true, const ValueKey('a'), null));
      c.select(null);
      expect((c.isEditing, c.selected), (true, null));
      expect(c.beginDrag, throwsAssertionError);
    });

    test('enter, select and exit notify once per change', () {
      final c = WpStartEditController();
      var notified = 0;
      c.addListener(() => notified++);
      expect(() => c.select(const ValueKey('a')), throwsAssertionError);
      c.enter(const ValueKey('a'));
      c.enter(const ValueKey('a'));
      c.select(const ValueKey('b'));
      expect((c.isEditing, c.selected, notified), (true, const ValueKey('b'), 2));
      c.exit();
      c.exit();
      expect((c.isEditing, c.selected, notified), (false, null, 3));
    });

    testWidgets('the scope rebuilds dependants', (tester) async {
      final c = WpStartEditController();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: WpStartEditScope(
          controller: c,
          child: Builder(
            builder: (context) =>
                Text('${WpStartEditScope.maybeOf(context)?.selected}'),
          ),
        ),
      ));
      expect(find.text('null'), findsOneWidget);
      c.enter(const ValueKey('t'));
      await tester.pump();
      expect(find.text("[<'t'>]"), findsOneWidget);
    });
  });

  group('reflow', () {
    test('resize cycles medium, small, wide and skips unsupported sizes', () {
      expect([
        wpStartNextSize(WpTileSize.medium),
        wpStartNextSize(WpTileSize.small),
        wpStartNextSize(WpTileSize.wide),
      ], [WpTileSize.small, WpTileSize.wide, WpTileSize.medium]);
      const noWide = {WpTileSize.small, WpTileSize.medium};
      expect(wpStartNextSize(WpTileSize.small, supported: noWide), WpTileSize.medium);
      expect(wpStartNextSize(WpTileSize.medium, supported: const {WpTileSize.medium}),
          WpTileSize.medium);
      expect(() => wpStartNextSize(WpTileSize.wide, supported: noWide), throwsAssertionError);
    });

    test('slots compare by value; a pin lands at medium', () {
      const a = WpStartSlot(key: ValueKey(1), row: 0, column: 2, size: WpTileSize.small);
      expect(a, const WpStartSlot(key: ValueKey(1), row: 0, column: 2, size: WpTileSize.small));
      expect(a == const WpStartSlot(key: ValueKey(1), row: 0, column: 2, size: WpTileSize.wide),
          isFalse);
      expect(const WpStartPin(ValueKey(2)).size, WpTileSize.medium);
    });
  });

  test('the background default parallax is the recorded constant', () {
    final background = WpStartBackground(
      image: MemoryImage(Uint8List(0)),
      controller: ScrollController(),
      child: const SizedBox(),
    );
    expect(background.parallax, WpLiveTileMotion.startBackgroundParallax.value);
  });
}
