import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_constants.dart';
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

late DateTime entered;

/// The edit-mode opacity the grid gives tile [id] (read from its render
/// object, which is private to the grid).
double _opacityOf(WidgetTester tester, String id) {
  RenderObject? node = tester.renderObject(find.byKey(ValueKey('box-$id')));
  while (node != null && node.runtimeType.toString() != '_RenderTileOpacity') {
    node = node.parent;
  }
  return (node! as dynamic).opacity as double;
}

/// A tile's centre at rest in the native test layout (row 0 at y = 56).
Offset _restCentre(String id) => switch (id) {
      'calendar' => const Offset(129, 56 + 444 + 105),
      _ => throw ArgumentError(id),
    };

Rect _rect(WidgetTester tester, String id) => tester.getRect(find.byKey(ValueKey('box-$id')));

/// Where edit mode puts a point of the grid that sits at [p] at rest: scaled
/// by 0.9 about the viewport's centre. The default test surface is 800x600,
/// so the hosts' 480x800 box is 480x600 there.
Offset _plane(Offset p, {Size viewport = const Size(480, 600)}) => Offset(
    viewport.width / 2 + 0.9 * (p.dx - viewport.width / 2),
    viewport.height / 2 + 0.9 * (p.dy - viewport.height / 2));

/// Lets edit-mode animations finish. The float never settles, so
/// `pumpAndSettle` can't be used while editing.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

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

    Widget scoped(List<WpTilePlacement> placements,
            {ValueChanged<WpStartChange>? onChange, bool scrollable = false, bool reduceMotion = false}) =>
        _host(
            WpStartEditScope(
              controller: controller,
              onChange: onChange,
              child: WpTileGrid(placements: placements, scrollable: scrollable),
            ),
            reduceMotion: reduceMotion);

    testWidgets('lifts the selected tile above the others, which recede', (tester) async {
      final placements = [_p('a', 0, 0), _p('b', 0, 2)];
      await tester.pumpWidget(scoped(placements));
      expect(_rect(tester, 'b').width, 210);
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      expect(_rect(tester, 'a').width, closeTo(210 * WpLiveTileMotion.editLiftedScale.value, 0.01));
      expect(_rect(tester, 'b').width, closeTo(210 * WpLiveTileMotion.editRecededScale.value, 0.01));
      // Measured (edit_entry_phone_r01-r03): 210 -> 175 px at 0.6 opacity.
      expect(_rect(tester, 'b').width, closeTo(175, 0.5));
      double opacityOf(String id) => _opacityOf(tester, id);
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
      await _settle(tester);
      controller.select(const ValueKey('gone'));
      await _settle(tester);
      controller.exit();
      await _settle(tester);
      expect(find.text('b:1'), findsOneWidget);
    });

    testWidgets('a tap on the lifted tile leaves edit mode (provisional) and never launches; WpTile affordances still work', (tester) async {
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
      await _settle(tester);
      await tester.tapAt(const Offset(120, 320));
      await _settle(tester);
      expect(taps, 1, reason: 'a tap in edit mode never launches');
      // Provisional (no capture): a tap on the lifted tile leaves edit mode.
      expect(controller.isEditing, isFalse);
      await tester.pumpAndSettle();
      controller.enter(const ValueKey('t'));
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Unpin'));
      expect(unpins, 1);
      expect(taps, 1);
    });

    testWidgets('a tap on another tile lifts it and never launches it', (tester) async {
      final taps = <String>[];
      WpTilePlacement tile(String id, int row, int column) => WpTilePlacement.sized(
            key: ValueKey(id),
            row: row,
            column: column,
            size: WpTileSize.medium,
            child: WpTile(key: ValueKey('box-$id'), onTap: () => taps.add(id), child: const SizedBox.expand()),
          );
      await tester.pumpWidget(scoped([tile('a', 0, 0), tile('b', 0, 2)]));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      // WP8.1 behaviour (owner's report; no capture yet).
      await tester.tapAt(_rect(tester, 'b').center);
      await _settle(tester);
      expect(controller.isEditing, isTrue);
      expect(controller.selected, const ValueKey('b'));
      expect(taps, isEmpty);
      // b is now lifted: full size.
      expect(_rect(tester, 'b').width, closeTo(210, 0.01));
    });

    testWidgets('a tap on empty grid space leaves edit mode (provisional)', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)]));
      // Outside edit mode, a tap there does nothing.
      await tester.tapAt(const Offset(129, 327));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      await tester.tapAt(const Offset(129, 327));
      await _settle(tester);
      expect(controller.isEditing, isFalse);
    });

    testWidgets('a tile is hit where it is drawn, not where its slot is', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2)], reduceMotion: true));
      controller.enter(const ValueKey('a'));
      await tester.pump();
      // b is drawn smaller than its slot: a tap just inside the slot's
      // edge, outside the drawn tile, is empty space.
      final drawn = _rect(tester, 'b');
      expect(drawn.width, lessThan(195));
      await tester.tapAt(Offset(drawn.right + 3, drawn.center.dy));
      await tester.pump();
      expect(controller.isEditing, isFalse);
      // a is drawn larger than its slot: a tap just inside its drawn edge
      // hits it.
      controller.enter(const ValueKey('b'));
      await tester.pump();
      controller.select(const ValueKey('a'));
      await tester.pump();
      final lifted = _rect(tester, 'a');
      await tester.tapAt(Offset(lifted.right - 3, lifted.center.dy));
      await tester.pump();
      expect(controller.isEditing, isFalse, reason: 'tap on the lifted tile');
    });

    testWidgets('the dragged tile follows the finger one to one', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)]));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      final before = _rect(tester, 'a').center;
      final gesture = await tester.startGesture(before);
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(70, 0));
      await tester.pump();
      expect(controller.dragging, const ValueKey('a'));
      expect((_rect(tester, 'a').center - before - const Offset(100, 0)).distance, lessThan(0.01));
      await gesture.up();
      await _settle(tester);
    });

    testWidgets('the drop cell accounts for the grid scale', (tester) async {
      final changes = <WpStartChange>[];
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)], onChange: changes.add));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      final gesture = await tester.startGesture(_rect(tester, 'a').center);
      await tester.pump(const Duration(milliseconds: 600));
      // 158 screen px: 1.58 cells of the scaled grid (pitch 111 x 0.9), so
      // column 2; unscaled it would be 1.42, column 1.
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(128, 0));
      await tester.pump();
      await gesture.up();
      await _settle(tester);
      final move = changes.single as WpStartMove;
      expect((move.row, move.column), (0, 2));
    });

    testWidgets('the float phase depends only on the key', (tester) async {
      Future<Offset> offsetAfter(String extra) async {
        await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2), if (extra.isNotEmpty) _p(extra, 4, 0)]));
        controller.enter(const ValueKey('a'));
        for (var i = 0; i < 13; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final at = _rect(tester, 'b').center;
        controller.exit();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        return at;
      }

      final first = await offsetAfter('');
      final second = await offsetAfter('');
      expect(first, second);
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
      await _settle(tester);
      // Same size: a swap. c is lifted, so exact; b recedes and floats.
      expect((_rect(tester, 'c').center - _plane(const Offset(351, 105))).distance, lessThan(0.01));
      expect((_rect(tester, 'b').center - _plane(const Offset(129, 327))).distance, lessThan(7));
    });

    testWidgets('in edit mode a hold lifts another tile and drags it; a fast move scrolls', (tester) async {
      final changes = <WpStartChange>[];
      final placements = [
        for (var row = 0; row < 12; row += 2) ...[_p('l$row', row, 0), _p('r$row', row, 2)],
      ];
      await tester.pumpWidget(scoped(placements, scrollable: true, onChange: changes.add));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      controller.enter(const ValueKey('l0'));
      await _settle(tester);

      // A fast move without a hold scrolls Start and drags nothing.
      await tester.dragFrom(const Offset(350, 500), const Offset(0, -200));
      await _settle(tester);
      expect(scroll.pixels, greaterThan(0));
      expect(changes, isEmpty);
      // Moving beyond the touch slop is not a tap: nothing is selected.
      expect(controller.selected, const ValueKey('l0'));
      expect(controller.isEditing, isTrue);
      scroll.jumpTo(0);
      await _settle(tester);

      final gesture = await tester.startGesture(const Offset(350, 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.selected, const ValueKey('r0'));
      await gesture.moveBy(const Offset(0, 30));
      await gesture.moveBy(const Offset(0, 200));
      await tester.pump();
      expect(controller.dragging, const ValueKey('r0'));
      await gesture.up();
      await _settle(tester);
      final move = changes.single as WpStartMove;
      expect((move.row, move.column), (2, 2));
      expect(scroll.pixels, 0);
      // The caller didn't apply the move: the tile settles back.
      expect((_rect(tester, 'r0').center - _plane(const Offset(351, 105))).distance, lessThan(0.01));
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
      await _settle(tester);
      final gesture = await tester.startGesture(const Offset(120, 100));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(const Offset(0.5, 0.5));
      await gesture.moveBy(const Offset(-1, 0.5));
      await tester.pump();
      expect(controller.dragging, isNull);
      await gesture.up();
      await _settle(tester);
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
      await _settle(tester);

      Future<void> dragBy(Offset offset) async {
        final gesture = await tester.startGesture(_rect(tester, 'c').center);
        await tester.pump(const Duration(milliseconds: 600));
        await gesture.moveBy(offset / 2);
        await gesture.moveBy(offset / 2);
        await tester.pump();
        expect(controller.dragging, const ValueKey('c'));
        await gesture.up();
        await _settle(tester);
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
      await _settle(tester);
      controller.exit();
      await _settle(tester);
      expect(find.text('a:1'), findsOneWidget);
      expect(find.text('b:1'), findsOneWidget);
      expect(find.text('c:1'), findsOneWidget);
    });

    testWidgets('with an unkeyed tile, nothing reorders and its state is kept', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('u', 0, 2, keyed: false), _p('c', 2, 0)]));
      await tester.tap(find.text('u:0'));
      await tester.pump();
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      expect(find.text('u:1'), findsOneWidget);
      controller.exit();
      await _settle(tester);
      expect(find.text('u:1'), findsOneWidget);
    });
  });

  group('native geometry and motion (start-screen-interactions-02)', () {
    late WpStartEditController controller;
    setUp(() => controller = WpStartEditController());
    tearDown(() => controller.dispose());

    /// A 480x800 screen whose scroll view puts row 0 at y = 56, as on the
    /// emulator.
    Future<void> native(WidgetTester tester, List<WpTilePlacement> placements, {bool reduceMotion = true}) async {
      tester.view
        ..physicalSize = const Size(480, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(480, 800), disableAnimations: reduceMotion),
          child: WpStartEditScope(
            controller: controller,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.only(top: 56),
                child: WpTileGrid(placements: placements),
              ),
            ),
          ),
        ),
      ));
    }

    // The Start of edit_entry_phone_r01-r03.
    List<WpTilePlacement> start({WpTileSize phone = WpTileSize.medium}) => [
          _p('phone', 0, 0, size: phone),
          _p('messaging', 0, 2, size: WpTileSize.small),
          _p('ie', 0, 3, size: WpTileSize.small),
          _p('mail', 1, 2, size: WpTileSize.small),
          _p('store', 1, 3, size: WpTileSize.small),
          _p('people', 2, 0),
          _p('music', 2, 2, size: WpTileSize.small),
          _p('xbox', 2, 3, size: WpTileSize.small),
          _p('office', 3, 2, size: WpTileSize.small),
          _p('onenote', 3, 3, size: WpTileSize.small),
          _p('calendar', 4, 0),
          _p('kids', 4, 2),
          _p('photos', 6, 0, size: WpTileSize.wide),
        ];

    void expectRect(Rect actual, Rect measured, {double tolerance = 1.5}) {
      expect(actual.left, closeTo(measured.left, tolerance), reason: '$actual vs $measured');
      expect(actual.top, closeTo(measured.top, tolerance), reason: '$actual vs $measured');
      expect(actual.right, closeTo(measured.right, tolerance), reason: '$actual vs $measured');
      expect(actual.bottom, closeTo(measured.bottom, tolerance), reason: '$actual vs $measured');
    }

    testWidgets('settled edit mode puts tiles where the emulator did', (tester) async {
      await native(tester, start());
      controller.enter(const ValueKey('phone'));
      await tester.pump();
      // Measured, inclusive pixels: lifted Phone x35..244 y80..289; receded
      // Calendar x52..226 y498..672 (edit_entry_phone_r01-r03, settled).
      expectRect(_rect(tester, 'phone'), const Rect.fromLTRB(35, 80, 245, 290));
      expectRect(_rect(tester, 'calendar'), const Rect.fromLTRB(52, 498, 227, 673));
      // Small receded tiles: 82 px (99 at rest).
      expect(_rect(tester, 'music').width, closeTo(82.5, 0.5));
    });

    testWidgets('a lifted small tile sits where People did (resize trials)', (tester) async {
      await native(tester, start(phone: WpTileSize.small));
      controller.enter(const ValueKey('phone'));
      await tester.pump();
      // resize_people_medium_r03 and resize_phone_r01: lifted small People
      // at x41..139 y85..183.
      expectRect(_rect(tester, 'phone'), const Rect.fromLTRB(41, 85, 140, 184));
    });

    testWidgets('the lifted tile pops after entry', (tester) async {
      await native(tester, start(), reduceMotion: false);
      controller.enter(const ValueKey('phone'));
      await tester.pump();
      Future<double> heightAt(int ms) async {
        await tester.pump(Duration(milliseconds: ms) - tester.binding.clock.now().difference(entered));
        return _rect(tester, 'phone').height;
      }
      // editLiftPop: about 1.05 to +260 ms, 0.98 from +350 to +600 ms.
      entered = tester.binding.clock.now();
      expect(await heightAt(200), closeTo(210 * 1.05, 0.6));
      expect(await heightAt(450), closeTo(210 * 0.98, 0.6));
      expect(await heightAt(900), closeTo(210, 0.01));
      controller.exit();
      await tester.pumpAndSettle();
    });

    testWidgets('receded tiles float along one line; not with reduced motion', (tester) async {
      await native(tester, start(), reduceMotion: false);
      controller.enter(const ValueKey('phone'));
      await _settle(tester);
      final rest = _plane(_restCentre('calendar'), viewport: const Size(480, 800));
      final offsets = <Offset>[];
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 230));
        offsets.add(_rect(tester, 'calendar').center - rest);
      }
      for (final offset in offsets) {
        expect(offset.dx.abs(), lessThanOrEqualTo(3.9 + 0.01));
        expect(offset.dy.abs(), lessThanOrEqualTo(4.6 + 0.01));
        // On the line through rest with slope 4.6 / 3.9.
        expect(offset.dy * 3.9 - offset.dx * 4.6, closeTo(0, 0.05));
      }
      final spread = offsets.map((o) => o.dy).reduce(math.max) - offsets.map((o) => o.dy).reduce(math.min);
      expect(spread, greaterThan(5), reason: 'it moves');
      controller.exit();
      await tester.pumpAndSettle();
      expect(_rect(tester, 'calendar').center, _restCentre('calendar'));

      await native(tester, start());
      controller.enter(const ValueKey('phone'));
      await tester.pump();
      final still = _rect(tester, 'calendar').center;
      await tester.pump(const Duration(seconds: 1));
      expect(_rect(tester, 'calendar').center, still);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a resize is faster than a move (resize trials)', (tester) async {
      await native(tester, [_p('a', 0, 0), _p('b', 0, 2)], reduceMotion: false);
      await native(tester, [_p('a', 0, 0, size: WpTileSize.small), _p('b', 2, 2)], reduceMotion: false);
      await tester.pump(const Duration(milliseconds: 78));
      // Measured at the first frame after tap-up (+65-78 ms): 0.78-0.90 of
      // the size change; the neighbour's move (row collapse) was at 0.60.
      final size = (210 - _rect(tester, 'a').width) / 111;
      expect(size, inInclusiveRange(0.78, 0.90));
      final move = (_rect(tester, 'b').top - 56) / 222;
      expect(move, closeTo(0.63, 0.05));
      await tester.pumpAndSettle();
    });

    testWidgets('unkeyed tiles recede too', (tester) async {
      await native(tester, [_p('a', 0, 0), _p('u', 0, 2, keyed: false)]);
      controller.enter(const ValueKey('a'));
      await tester.pump();
      expect(_rect(tester, 'u').width, closeTo(175, 0.5));
      expect(_opacityOf(tester, 'u'), closeTo(0.6, 1e-9));
    });
  });

  testWidgets('at rest the grid adds no layers; in edit mode only opacity layers', (tester) async {
    final controller = WpStartEditController();
    addTearDown(controller.dispose);
    int containers() => tester.layers.whereType<ContainerLayer>().length;
    int transforms() => tester.layers.whereType<TransformLayer>().length;
    await tester.pumpWidget(_host(const SizedBox()));
    final baseline = containers();
    final baselineTransforms = transforms();
    final placements = [_p('a', 0, 0), _p('u', 0, 2, keyed: false)];
    for (final widget in [
      WpTileGrid(placements: placements),
      WpStartEditScope(controller: controller, child: WpTileGrid(placements: placements)),
    ]) {
      await tester.pumpWidget(_host(widget));
      expect(containers(), baseline);
    }
    // Edit mode, settled (reduced motion: no float): the receded tile's 0.6
    // opacity needs a layer, so the grid's scale becomes one transform layer
    // above it; the tiles' own scales add none.
    await tester.pumpWidget(_host(
      WpStartEditScope(controller: controller, child: WpTileGrid(placements: placements)),
      reduceMotion: true,
    ));
    controller.enter(const ValueKey('a'));
    await tester.pump();
    expect(_rect(tester, 'u').width, closeTo(175, 0.5));
    expect(transforms(), baselineTransforms + 1);
    expect(containers(), baseline + 2);
    controller.exit();
    await tester.pump();
    expect(containers(), baseline);
  });
}
