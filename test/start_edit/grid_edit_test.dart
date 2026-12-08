import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
import 'package:wp_pivot_flutter/src/start_edit/edit_scope.dart';
import 'package:wp_pivot_flutter/src/start_edit/reflow.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

const _placementTime = Duration(milliseconds: 470);

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(480, 800), disableAnimations: reduceMotion),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 480, height: 800, child: child),
          ),
        ),
      ),
    );

/// A tile that counts its own builds' state: proves State survives.
class _Counter extends StatefulWidget {
  const _Counter(this.id);
  final String id;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => taps++),
        child: ColoredBox(
          key: ValueKey('box-${widget.id}'),
          color: Colors.blue,
          child: Text('${widget.id}:$taps', textDirection: TextDirection.ltr),
        ),
      );
}

WpTilePlacement _p(String id, int row, int column, {WpTileSize size = WpTileSize.medium, bool keyed = true, Widget? child}) =>
    WpTilePlacement.sized(
      key: keyed ? ValueKey(id) : null,
      row: row,
      column: column,
      size: size,
      child: child ?? _Counter(id),
    );

Rect _rect(WidgetTester tester, String id) => tester.getRect(find.byKey(ValueKey('box-$id')));

/// Placements from reflow slots, so tests drive the grid like a caller.
List<WpTilePlacement> _fromSlots(List<WpStartSlot> slots, Widget Function(LocalKey) child) => [
      for (final slot in slots)
        WpTilePlacement.sized(
          key: slot.key,
          row: slot.row,
          column: slot.column,
          size: slot.size,
          child: child(slot.key),
        ),
    ];

void main() {
  test('placement constants match the test timing', () {
    expect(WpLiveTileMotion.editPlacementDuration.value, _placementTime);
  });

  test('placement curve reproduces the native row collapse (resize_people_medium_r03)', () {
    // Progress of the tiles below, at frames sampled this long after tap-up
    // (capture start); frames are about 75 ms apart.
    const measured = {72: 0.60, 152: 0.88, 223: 0.97, 296: 0.99};
    final curve = WpLiveTileMotion.editPlacementCurve.value;
    for (final MapEntry(key: ms, value: progress) in measured.entries) {
      expect(curve.transform(ms / _placementTime.inMilliseconds), closeTo(progress, 0.03),
          reason: '+$ms ms');
    }
  });

  group('animated placement', () {
    testWidgets('a keyed tile moves to its new placement and rests exactly', (tester) async {
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0)])));
      expect(_rect(tester, 'a'), const Rect.fromLTWH(24, 0, 210, 210));
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 2, 2)])));
      await tester.pump(_placementTime ~/ 2);
      final mid = _rect(tester, 'a');
      expect(mid.left, inExclusiveRange(24, 246));
      expect(mid.top, inExclusiveRange(0, 222));
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a'), const Rect.fromLTWH(246, 222, 210, 210));
    });

    testWidgets('a resize animates its size', (tester) async {
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0)])));
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0, size: WpTileSize.wide)])));
      await tester.pump(_placementTime ~/ 2);
      expect(_rect(tester, 'a').width, inExclusiveRange(210, 432));
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a'), const Rect.fromLTWH(24, 0, 432, 210));
    });

    testWidgets('a retarget mid-move starts from where the tile is', (tester) async {
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0)])));
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 4, 0)])));
      await tester.pump(_placementTime ~/ 2);
      final mid = _rect(tester, 'a').top;
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0)])));
      await tester.pump();
      expect(_rect(tester, 'a').top, closeTo(mid, 1));
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a').top, 0);
    });

    testWidgets('new keys, unkeyed tiles and reduced motion jump', (tester) async {
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('u', 0, 0, keyed: false)])));
      await tester.pumpWidget(_host(WpTileGrid(placements: [
        _p('u', 2, 0, keyed: false),
        _p('new', 0, 2),
      ])));
      expect(_rect(tester, 'u').top, 222);
      expect(_rect(tester, 'new'), const Rect.fromLTWH(246, 0, 210, 210));
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0)]), reduceMotion: true));
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 2, 0)]), reduceMotion: true));
      expect(_rect(tester, 'a').top, 222);
    });

    testWidgets('tiles keep their state when placements move', (tester) async {
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('a', 0, 0), _p('b', 0, 2)])));
      await tester.tap(find.text('a:0'));
      await tester.pump();
      await tester.pumpWidget(_host(WpTileGrid(placements: [_p('b', 0, 0), _p('a', 2, 0)])));
      await tester.pumpAndSettle();
      expect(find.text('a:1'), findsOneWidget);
    });
  });

  group('edit mode', () {
    late WpStartEditController controller;
    setUp(() => controller = WpStartEditController());
    tearDown(() => controller.dispose());

    Widget scoped(List<WpTilePlacement> placements, {ValueChanged<WpStartChange>? onChange, bool scrollable = false}) =>
        _host(WpStartEditScope(
          controller: controller,
          onChange: onChange,
          child: WpTileGrid(placements: placements, scrollable: scrollable),
        ));

    testWidgets('lifts the selected tile above the others, which recede', (tester) async {
      final placements = [_p('a', 0, 0), _p('b', 0, 2)];
      await tester.pumpWidget(scoped(placements));
      expect(_rect(tester, 'b').width, 210);
      controller.enter(const ValueKey('a'));
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a').width, closeTo(210 * WpLiveTileMotion.editLiftedScale.value, 0.01));
      expect(_rect(tester, 'b').width, closeTo(210 * WpLiveTileMotion.editRecededScale.value, 0.01));
      // Measured (edit_entry_phone_r01-r03): 210 -> 175 px at 0.6 opacity.
      expect(_rect(tester, 'b').width, closeTo(175, 0.5));
      double opacityOf(String id) => tester
          .widget<AnimatedOpacity>(find.ancestor(of: find.byKey(ValueKey('box-$id')), matching: find.byType(AnimatedOpacity)))
          .opacity;
      expect(opacityOf('a'), 1.0);
      expect(opacityOf('b'), 0.6);
      // The lifted tile is painted last.
      final order = tester
          .widgetList<Positioned>(find.descendant(of: find.byType(Stack), matching: find.byType(Positioned)))
          .map((p) => p.key)
          .toList();
      expect(order.last, const ValueKey('a'));
      controller.exit();
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a'), const Rect.fromLTWH(24, 0, 210, 210));
      expect(_rect(tester, 'b'), const Rect.fromLTWH(246, 0, 210, 210));      expect(opacityOf('b'), 1.0);
    });

    testWidgets('keeps tile state through edit mode; tolerates an unknown key', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2)]));
      await tester.tap(find.text('b:0'));
      await tester.pump();
      controller.enter(const ValueKey('b'));
      await tester.pumpAndSettle();
      controller.select(const ValueKey('gone'));
      await tester.pumpAndSettle();
      controller.exit();
      await tester.pumpAndSettle();
      expect(find.text('b:1'), findsOneWidget);
    });

    testWidgets('taps do not reach tiles; WpTile affordances still work', (tester) async {
      var taps = 0;
      var unpins = 0;
      await tester.pumpWidget(scoped([
        WpTilePlacement.sized(
          key: const ValueKey('t'),
          row: 2,
          column: 0,
          size: WpTileSize.medium,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => WpTile(
              editing: controller.isEditing,
              onTap: () => taps++,
              onUnpin: () => unpins++,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ]));
      await tester.tapAt(const Offset(120, 320));
      expect(taps, 1);
      controller.enter(const ValueKey('t'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(120, 320));
      await tester.pumpAndSettle();
      expect(taps, 1);
      await tester.tap(find.bySemanticsLabel('Unpin'));
      expect(unpins, 1);
    });

    testWidgets('hold-then-drag in one gesture drops a WpStartMove, inside a scroll view', (tester) async {
      final changes = <WpStartChange>[];
      var slots = const [
        WpStartSlot(key: ValueKey('a'), row: 0, column: 0, size: WpTileSize.medium),
        WpStartSlot(key: ValueKey('b'), row: 0, column: 2, size: WpTileSize.medium),
        WpStartSlot(key: ValueKey('c'), row: 2, column: 0, size: WpTileSize.medium),
      ];
      late StateSetter rebuild;
      await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
        rebuild = setState;
        return scoped(
          _fromSlots(
            slots,
            (key) => WpTile(
              onTap: () {},
              onLongPress: () => controller.enter(key),
              child: ColoredBox(key: ValueKey('box-${(key as ValueKey<String>).value}'), color: Colors.red),
            ),
          ),
          scrollable: true,
          onChange: (change) {
            changes.add(change);
            rebuild(() => slots = wpStartReflow(slots, change));
          },
        );
      }));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable)).position;

      final gesture = await tester.startGesture(_rect(tester, 'c').center);
      await tester.pump(const Duration(milliseconds: 600));
      expect((controller.isEditing, controller.selected), (true, const ValueKey('c')));
      // Drag c up and right by one medium: onto b's cells.
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(22.2, -22.2));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.dragging, const ValueKey('c'));
      expect(_rect(tester, 'c').topLeft.dx, greaterThan(200));
      await gesture.up();
      await tester.pump();
      expect(changes, hasLength(1));
      final move = changes.single as WpStartMove;
      expect((move.key, move.row, move.column), (const ValueKey('c'), 0, 2));
      expect((controller.isEditing, controller.selected, controller.dragging), (true, const ValueKey('c'), null));
      expect(scroll.pixels, 0);
      await tester.pumpAndSettle();
      // Same size: provisional swap.
      // Centres, since b recedes in edit mode.
      expect(_rect(tester, 'c').center, const Offset(351, 105));
      expect(_rect(tester, 'b').center, const Offset(129, 327));
    });

    testWidgets('in edit mode a hold lifts another tile and drags it; a fast move scrolls', (tester) async {
      final changes = <WpStartChange>[];
      final placements = [
        for (var row = 0; row < 12; row += 2) ...[_p('l$row', row, 0), _p('r$row', row, 2)],
      ];
      await tester.pumpWidget(scoped(placements, scrollable: true, onChange: changes.add));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      controller.enter(const ValueKey('l0'));
      await tester.pumpAndSettle();

      // A fast move without a hold scrolls Start and drags nothing.
      await tester.dragFrom(const Offset(350, 500), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(scroll.pixels, greaterThan(0));
      expect(changes, isEmpty);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(const Offset(350, 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.selected, const ValueKey('r0'));
      await gesture.moveBy(const Offset(0, 30));
      await gesture.moveBy(const Offset(0, 200));
      await tester.pump();
      expect(controller.dragging, const ValueKey('r0'));
      await gesture.up();
      await tester.pumpAndSettle();
      final move = changes.single as WpStartMove;
      expect((move.row, move.column), (2, 2));
      expect(scroll.pixels, 0);
      // The caller didn't apply the move: the tile settles back.
      expect(_rect(tester, 'r0').center, const Offset(351, 105));
    });
  });

  group('edit mode, more', () {
    late WpStartEditController controller;
    setUp(() => controller = WpStartEditController());
    tearDown(() => controller.dispose());

    Widget scoped(List<WpTilePlacement> placements, {ValueChanged<WpStartChange>? onChange}) =>
        _host(WpStartEditScope(
          controller: controller,
          onChange: onChange,
          child: WpTileGrid(placements: placements),
        ));

    testWidgets('a hold with finger jitter reports no move and no drag', (tester) async {
      final changes = <WpStartChange>[];
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2)], onChange: changes.add));
      controller.enter(const ValueKey('a'));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(const Offset(120, 100));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(const Offset(0.5, 0.5));
      await gesture.moveBy(const Offset(-1, 0.5));
      await tester.pump();
      expect(controller.dragging, isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
    });

    testWidgets('a drop past the grid edges is clamped to a valid cell before reflow', (tester) async {
      final changes = <WpStartChange>[];
      final slots = [
        const WpStartSlot(key: ValueKey('a'), row: 0, column: 0, size: WpTileSize.medium),
        const WpStartSlot(key: ValueKey('b'), row: 0, column: 2, size: WpTileSize.medium),
        const WpStartSlot(key: ValueKey('c'), row: 2, column: 2, size: WpTileSize.medium),
      ];
      await tester.pumpWidget(scoped(_fromSlots(slots, (key) => _Counter((key as ValueKey<String>).value)),
          onChange: changes.add));
      controller.enter(const ValueKey('c'));
      await tester.pumpAndSettle();

      Future<void> dragBy(Offset offset) async {
        final gesture = await tester.startGesture(_rect(tester, 'c').center);
        await tester.pump(const Duration(milliseconds: 600));
        await gesture.moveBy(offset / 2);
        await gesture.moveBy(offset / 2);
        await tester.pump();
        expect(controller.dragging, const ValueKey('c'));
        await gesture.up();
        await tester.pumpAndSettle();
      }

      // Far up and right: row -1.3 and column 5.3 unclamped.
      await dragBy(const Offset(400, -400));
      // Far left, same row: column -2.2 unclamped.
      await dragBy(const Offset(-500, 0));
      expect([
        for (final change in changes) ((change as WpStartMove).row, change.column),
      ], [(0, 2), (2, 0)]);
      // Every reported move is inside the grid, so wpStartReflow accepts it.
      for (final change in changes) {
        expect(() => wpStartReflow(slots, change), returnsNormally);
      }
    });

    testWidgets('lifting the first tile reorders paint but keeps keyed state', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2), _p('c', 2, 0)]));
      for (final id in ['a', 'b', 'c']) {
        await tester.tap(find.text('$id:0'));
      }
      await tester.pump();
      controller.enter(const ValueKey('a'));
      await tester.pumpAndSettle();
      controller.exit();
      await tester.pumpAndSettle();
      expect(find.text('a:1'), findsOneWidget);
      expect(find.text('b:1'), findsOneWidget);
      expect(find.text('c:1'), findsOneWidget);
    });

    testWidgets('with an unkeyed tile, nothing reorders and its state is kept', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('u', 0, 2, keyed: false), _p('c', 2, 0)]));
      await tester.tap(find.text('u:0'));
      await tester.pump();
      controller.enter(const ValueKey('a'));
      await tester.pumpAndSettle();
      expect(find.text('u:1'), findsOneWidget);
      controller.exit();
      await tester.pumpAndSettle();
      expect(find.text('u:1'), findsOneWidget);
    });
  });

  testWidgets('at rest, the grid adds no compositing layers', (tester) async {
    final controller = WpStartEditController();
    addTearDown(controller.dispose);
    for (final widget in [
      WpTileGrid(placements: [_p('a', 0, 0), _p('u', 0, 2, keyed: false)]),
      WpStartEditScope(
        controller: controller,
        child: WpTileGrid(placements: [_p('a', 0, 0), _p('u', 0, 2, keyed: false)]),
      ),
    ]) {
      await tester.pumpWidget(_host(widget));
      final transforms = tester.renderObjectList<RenderTransform>(
          find.descendant(of: find.byType(WpTileGrid), matching: find.byType(Transform)));
      expect(transforms, isNotEmpty);
      for (final transform in transforms) {
        expect(transform.debugLayer, isNull);
      }
    }
  });
}
