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

WpTileSize _sizeOf(WpTilePlacement p) =>
    WpTileSize.values.firstWhere((s) => s.rowSpan == p.rowSpan && s.columnSpan == p.columnSpan);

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

    testWidgets('the edit buttons keep their size through a resize', (tester) async {
      Widget at(WpTileSize size) => scoped([
            WpTilePlacement.sized(
              key: const ValueKey('t'),
              row: 0,
              column: 0,
              size: size,
              child: WpTile(
                size: size,
                editing: true,
                onUnpin: () {},
                onResize: () {},
                child: const SizedBox.expand(),
              ),
            ),
          ]);
      Size button() => tester.getSize(find.byKey(const ValueKey('wp-tile-edit-visual-resize')));
      await tester.pumpWidget(at(WpTileSize.medium));
      controller.enter(const ValueKey('t'));
      await _settle(tester);
      final rest = button();
      // Medium to small: on the first frames the tile is still laid out
      // near medium size; the buttons must not scale with it.
      await tester.pumpWidget(at(WpTileSize.small));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(button().width, closeTo(rest.width, 0.5));
      }
      await _settle(tester);
      expect(button().width, closeTo(rest.width, 0.5));
    });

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

    testWidgets('a tap on the lifted tile leaves edit mode and never launches (tap_lifted_tile r01-r03); WpTile affordances still work', (tester) async {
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
      // tap_lifted_tile_r01-r03: a tap on the lifted tile leaves edit mode.
      expect(controller.isEditing, isFalse);
      await tester.pumpAndSettle();
      controller.enter(const ValueKey('t'));
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Unpin'));
      expect(unpins, 1);
      expect(taps, 1);
    });

    testWidgets('a tap on another tile lifts it and never launches it (tap_other_tile r01-r03)', (tester) async {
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
      // tap_other_tile_r01-r03: the tapped tile is lifted, never launched.
      await tester.tapAt(_rect(tester, 'b').center);
      await _settle(tester);
      expect(controller.isEditing, isTrue);
      expect(controller.selected, const ValueKey('b'));
      expect(taps, isEmpty);
      // b is now lifted: full size.
      expect(_rect(tester, 'b').width, closeTo(210, 0.01));
    });

    testWidgets('a tap on empty grid space leaves edit mode (tap_empty_start r01-r03)', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)]));
      // Outside edit mode, a tap there does nothing.
      await tester.tapAt(const Offset(129, 327));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      await tester.tapAt(const Offset(129, 327));
      await _settle(tester);
      expect(controller.isEditing, isFalse);
    });

    testWidgets('a tap outside the grid leaves edit mode; a drag there does not (tap_outside_grid r01-r03)', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)]));
      // Outside edit mode nothing happens.
      await tester.tapAt(const Offset(10, 100));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      // In edit mode the plane is scaled to 0.9: x = 10 is in the page's
      // margin, outside the grid.
      expect(_rect(tester, 'a').left, greaterThan(20));
      await tester.dragFrom(const Offset(10, 100), const Offset(0, 100));
      await _settle(tester);
      expect(controller.isEditing, isTrue, reason: 'a drag is not a tap');
      await tester.tapAt(const Offset(10, 100));
      await _settle(tester);
      expect(controller.isEditing, isFalse);
      // Below the grid's rows, too.
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      await tester.tapAt(const Offset(240, 590));
      await _settle(tester);
      expect(controller.isEditing, isFalse);
    });

    testWidgets('a tap outside the grid leaves edit mode in its own scroll view too', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 2, 2)], scrollable: true));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      await tester.dragFrom(const Offset(10, 100), const Offset(0, 100));
      await _settle(tester);
      expect(controller.isEditing, isTrue, reason: 'a drag is not a tap');
      await tester.tapAt(const Offset(10, 100));
      await _settle(tester);
      expect(controller.isEditing, isFalse);
    });

    testWidgets('Back leaves edit mode instead of popping (back_in_edit r01-r03)', (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: const SizedBox()));
      navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (context) => WpStartEditScope(
          controller: controller,
          child: WpTileGrid(placements: [_p('a', 0, 0), _p('b', 2, 2)]),
        ),
      ));
      await tester.pumpAndSettle();
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(controller.isEditing, isFalse);
      expect(find.byType(WpTileGrid), findsOneWidget, reason: 'the page stays');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(WpTileGrid), findsNothing, reason: 'out of edit mode, Back pops');
    });

    // Exponent 6 ease-out over [ms], at [t] ms.
    double eased(double t, int ms) => (1 - math.exp(-6 * t / ms)) / (1 - math.exp(-6));

    testWidgets('leaving edit mode starts fast and takes 360 ms; a change of lifted tile 190 ms (taps r01-r03)', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2), _p('c', 2, 0)]));
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      // c recedes in edit mode. Its width, which the float doesn't move (the
      // tile's rect leaves out the plane's scale), follows the progress p.
      double width(double p) => 210 * (1 - p * (1 - WpLiveTileMotion.editRecededScale.value));
      expect(_rect(tester, 'c').width, closeTo(width(1), 0.01));
      controller.exit();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // Calendar's edge in the exits was about 0.44 of the way one frame
      // (about 40 ms of motion) in, 0.8 at about 100 ms: eased out, not in.
      expect(_rect(tester, 'c').width, closeTo(width(1 - eased(60, 360)), 0.5));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_rect(tester, 'c').width, 210);
      // A change of lifted tile: a recedes over 190 ms.
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      final lifted = _rect(tester, 'a').width;
      controller.select(const ValueKey('b'));
      await _settle(tester);
      final receded = _rect(tester, 'a').width;
      controller.select(const ValueKey('a'));
      await _settle(tester);
      controller.select(const ValueKey('b'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect((lifted - _rect(tester, 'a').width) / (lifted - receded), closeTo(eased(60, 190), 0.02));
      // b, newly lifted, pops to about 1.04 at 100 ms (editSelectPop;
      // tap_other_tile_r01-r02: 216-218 px against 210 lifted).
      await tester.pump(const Duration(milliseconds: 40));
      final size = 1 - (1 - eased(100, 190)) * (1 - WpLiveTileMotion.editRecededScale.value);
      expect(_rect(tester, 'b').width, closeTo(210 * size * 1.04, 0.5));
      await tester.pump(const Duration(milliseconds: 200));
      expect(_rect(tester, 'b').width, closeTo(210, 0.01));
      controller.exit();
      await tester.pumpAndSettle();
    });

    testWidgets('leaving edit mode: the float stops at once; opacity and the lifted tile take 220 ms (exit_* r01-r03)', (tester) async {
      await tester.pumpWidget(scoped([_p('a', 0, 0), _p('b', 0, 2), _p('c', 2, 0)]));
      // c's float: its offset from where the plane alone puts it, measured
      // from a, the lifted tile, which doesn't float.
      final gap = _rect(tester, 'c').center - _rect(tester, 'a').center;
      double float(double plane) => (_rect(tester, 'c').center - _rect(tester, 'a').center - gap * plane).distance;
      controller.enter(const ValueKey('a'));
      await _settle(tester);
      final edit = WpLiveTileMotion.editPlaneScale.value;
      for (var i = 0; i < 80 && float(edit) < 1; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(float(edit), greaterThan(1));
      controller.exit();
      await tester.pump();
      // Kid's Corner was back on its unfloated place, width and opacity
      // unchanged, a frame or two before the scale moved.
      expect(float(edit), lessThan(0.01));
      await tester.pump(const Duration(milliseconds: 60));
      final plane = 1 - WpLiveTileMotion.editPlaneScale.value;
      final slow = 1 - eased(60, 360), fast = 1 - eased(60, 220);
      // Opacity (Kid's Corner's blue level) and the lifted tile's own scale
      // ease out over 220 ms; the plane over 360 ms, so Phone, 210 px in edit
      // mode and at rest, was about 206 px midway.
      expect(_opacityOf(tester, 'c'), closeTo(1 - fast * (1 - WpLiveTileMotion.editRecededOpacity.value), 0.005));
      expect(_rect(tester, 'a').width, closeTo(210 * (1 - slow * plane) / (1 - fast * plane), 0.2));
      expect(_rect(tester, 'a').width, lessThan(207.5));
      expect(float(1 - slow * plane), lessThan(0.01), reason: 'no float while leaving');
      await tester.pump(const Duration(milliseconds: 170));
      expect(_opacityOf(tester, 'c'), closeTo(1, 0.003));
      await tester.pump(const Duration(milliseconds: 140));
      expect(_rect(tester, 'a').width, closeTo(210, 0.01));
      expect(_opacityOf(tester, 'c'), 1);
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

    // dwell_reorder_phone_to_people_r01-r04 and every later drag trial: a
    // new touch on the lifted tile drags it at once (r01 frame 8, the first
    // move, already shows it 22 px down), and it is drawn at 0.85 opacity
    // until release (frames 8-56; full again at frame 57).
    testWidgets('the lifted tile drags without a new hold, at 0.85 opacity, inside a scroll view', (tester) async {
      final changes = <WpStartChange>[];
      final placements = [
        for (var row = 0; row < 12; row += 2) ...[_p('l$row', row, 0), _p('r$row', row, 2)],
      ];
      await tester.pumpWidget(scoped(placements, scrollable: true, onChange: changes.add));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      controller.enter(const ValueKey('l4'));
      await _settle(tester);
      expect(_opacityOf(tester, 'l4'), 1.0);

      // Up: a move Start could scroll by, had the drag not won.
      final gesture = await tester.startGesture(_rect(tester, 'l4').center);
      await tester.pump();
      expect(_opacityOf(tester, 'l4'), 1.0, reason: 'touch-down alone is not a drag');
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -22.2));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.dragging, const ValueKey('l4'));
      expect(scroll.pixels, 0, reason: 'the drag wins over scrolling');
      expect(_opacityOf(tester, 'l4'), closeTo(0.85, 1e-9));
      expect(_opacityOf(tester, 'r0'), closeTo(0.6, 1e-9), reason: 'the others stay receded');
      await gesture.up();
      await tester.pump();
      expect(_opacityOf(tester, 'l4'), 1.0, reason: 'a step back at release');
      final move = changes.single as WpStartMove;
      expect((move.key, move.row, move.column), (const ValueKey('l4'), 2, 0));
      expect(scroll.pixels, 0);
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

    // --- make room before release (start-screen-interactions-02, dwell
    // and slow trials). Pointer streams are the delivered events of the
    // native trials: (ms after touch-down, y), x = 129 throughout. The native
    // trials drag the selected tile without a new hold; the grid needs one,
    // so each replay holds 600 ms first and then replays from its first move.

    // dwell_reorder_phone_to_people_r01: Phone onto People, still from
    // 1453 ms, released at 3203 ms.
    const dwellR01 = <(int, int)>[
      (99, 171), (181, 182), (253, 193), (323, 205), (388, 216), (445, 227), (523, 238), //
      (599, 249), (670, 260), (733, 272), (804, 283), (866, 294), (942, 305), (1016, 316),
      (1088, 327), (1151, 338), (1225, 350), (1302, 361), (1375, 372), (1453, 383),
    ];
    const dwellR01Up = 3203;
    // slow_drag_across_tiles_r01, the first 3.4 s (down to y 346).
    const slowR01 = <(int, int)>[
      (74, 164), (149, 168), (225, 172), (300, 176), (372, 180), (448, 184), (523, 188), //
      (599, 192), (661, 196), (734, 200), (812, 204), (885, 209), (960, 213), (1020, 217),
      (1092, 221), (1165, 225), (1240, 229), (1305, 233), (1373, 237), (1442, 241),
      (1510, 245), (1588, 249), (1657, 253), (1720, 257), (1781, 261), (1856, 265),
      (1928, 269), (2006, 273), (2067, 277), (2124, 281), (2187, 285), (2259, 289),
      (2345, 294), (2417, 298), (2490, 302), (2582, 306), (2638, 310), (2697, 314),
      (2773, 318), (2848, 322), (2946, 326), (3025, 330), (3113, 334), (3196, 338),
      (3312, 342), (3385, 346),
    ];

    // People's centre on screen at rest in edit mode (row 2), and where the
    // previews put it: row 3 (target row 1) and row 0 (target row 2, swap).
    const peopleRow2 = 384.7, peopleRow3 = 484.6, peopleRow0 = 184.9;

    /// The native Start in a 480x800 screen whose caller applies each
    /// WpStartMove with wpStartReflow (when [apply]).
    Future<List<WpStartChange>> mutable(WidgetTester tester,
        {bool apply = true, bool reduceMotion = false, List<WpTilePlacement>? from}) async {
      tester.view
        ..physicalSize = const Size(480, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final changes = <WpStartChange>[];
      var slots = [
        for (final p in from ?? start()) WpStartSlot(key: p.key!, row: p.row, column: p.column, size: _sizeOf(p)),
      ];
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(480, 800), disableAnimations: reduceMotion),
          child: StatefulBuilder(
            builder: (context, setState) => WpStartEditScope(
              controller: controller,
              onChange: (change) {
                changes.add(change);
                if (apply) setState(() => slots = wpStartReflow(slots, change));
              },
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.only(top: 56),
                  child: WpTileGrid(placements: [
                    for (final slot in slots)
                      _p((slot.key as ValueKey<String>).value, slot.row, slot.column, size: slot.size),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ));
      return changes;
    }

    /// Holds on Phone, then replays [stream]; calls [sample] after each move
    /// with the stream time.
    Future<TestGesture> replay(WidgetTester tester, List<(int, int)> stream, {void Function(int ms)? sample}) async {
      controller.enter(const ValueKey('phone'));
      await _settle(tester);
      final gesture = await tester.startGesture(const Offset(129, 160));
      await tester.pump(const Duration(milliseconds: 600));
      var last = 0;
      for (final (ms, y) in stream) {
        await tester.pump(Duration(milliseconds: ms - last));
        await gesture.moveTo(Offset(129, y.toDouble()));
        last = ms;
        sample?.call(ms);
      }
      return gesture;
    }

    double peopleY(WidgetTester tester) => _rect(tester, 'people').center.dy;

    testWidgets('a fast drag makes no room; holding still makes room after 150 ms (dwell r01-r04)', (tester) async {
      await mutable(tester);
      final before = <double>[];
      final gesture = await replay(tester, dwellR01, sample: (_) => before.add(peopleY(tester)));
      // While moving at about 150 px/s nothing made room, although the
      // target was People's cell from 942 ms on.
      for (final y in before) {
        expect(y, closeTo(peopleRow2, 8));
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(peopleY(tester), closeTo(peopleRow2, 8), reason: 'still under the tile at +100 ms');
      await tester.pump(const Duration(milliseconds: 50));
      // The timer fired at +150 ms; the move starts with this frame.
      final start = peopleY(tester);
      await tester.pump(const Duration(milliseconds: 60));
      // editMakeRoomDuration: 1 - e^(-t / 60 ms), so 0.63 at +60 ms.
      final progress = (start - peopleY(tester)) / (peopleRow2 - peopleRow0);
      expect(progress, closeTo(0.63, 0.06));
      await tester.pump(const Duration(milliseconds: 600));
      expect(peopleY(tester), closeTo(peopleRow0, 8), reason: 'in Phone\'s place before release');
      await tester.pump(Duration(milliseconds: dwellR01Up - 1453 - 810));
      final held = _rect(tester, 'people');
      await gesture.up();
      await tester.pump();
      // The caller applied the swap: People doesn't move at release.
      expect((_rect(tester, 'people').center - held.center).distance, lessThan(1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(peopleY(tester), closeTo(peopleRow0, 8));
      controller.exit();
      await tester.pumpAndSettle();
      expect(_rect(tester, 'people').top, 56, reason: 'People now at row 0');
    });

    testWidgets('a slow drag makes room as it goes (slow_drag_across_tiles_r01)', (tester) async {
      await mutable(tester);
      final samples = <(int, double)>[];
      final gesture = await replay(tester, slowR01, sample: (ms) => samples.add((ms, peopleY(tester))));
      Iterable<double> between(int from, int to) => [
            for (final (ms, y) in samples)
              if (ms >= from && ms <= to) y,
          ];
      // Target row 0 (its own cell) until y 210 (960 ms): nothing moves.
      for (final y in between(0, 950)) {
        expect(y, closeTo(peopleRow2, 8));
      }
      // Target row 1 from 960 ms: everything from row 1 down moves a row.
      // Natively it started 0-40 ms after the crossing (host clock).
      expect(between(960, 1240).any((y) => y > (peopleRow2 + peopleRow3) / 2), isTrue);
      for (final y in between(1500, 2600)) {
        expect(y, closeTo(peopleRow3, 8));
      }
      // Target row 2 (People's cell) from 2638 ms: the swap; natively
      // 50-120 ms after the crossing, the finger still moving.
      expect(between(2638, 2946).any((y) => y < (peopleRow3 + peopleRow0) / 2), isTrue);
      expect(between(3196, 3385).last, closeTo(peopleRow0, 8));
      // Moving back to its own cell: the others go back.
      await gesture.moveTo(const Offset(129, 160));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));
      expect(peopleY(tester), closeTo(peopleRow2, 8));
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
    });

    // restore_store_up_r01-r03: Store moved into the empty cell beside Mail,
    // which empties row 2. Nothing moved while it hovered (Music at y 395
    // until release); after release row 2 went and everything below moved up
    // a row (Music at y 289 by +250 ms).
    testWidgets('onto empty cells nothing makes room; the emptied row goes after release (restore_store_up r01-r03)', (tester) async {
      final changes = await mutable(tester, from: [
        _p('phone', 0, 0),
        _p('messaging', 0, 2, size: WpTileSize.small),
        _p('ie', 0, 3, size: WpTileSize.small),
        _p('mail', 1, 2, size: WpTileSize.small),
        _p('store', 2, 3, size: WpTileSize.small),
        _p('people', 3, 0),
        _p('music', 3, 2, size: WpTileSize.small),
        _p('xbox', 3, 3, size: WpTileSize.small),
        _p('office', 4, 2, size: WpTileSize.small),
        _p('onenote', 4, 3, size: WpTileSize.small),
        _p('calendar', 5, 0),
        _p('kids', 5, 2),
        _p('photos', 7, 0, size: WpTileSize.wide),
      ]);
      controller.enter(const ValueKey('store'));
      await _settle(tester);
      final musicAt = _rect(tester, 'music').top;
      final storeAt = _rect(tester, 'store').center;
      final gesture = await tester.startGesture(storeAt);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 60));
      }
      // Past the hover delay, then long enough for a preview to finish.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));
      // Receded tiles float a few pixels.
      expect(_rect(tester, 'music').top, closeTo(musicAt, 8), reason: 'no preview of the collapse');
      await gesture.up();
      await tester.pump();
      final move = changes.single as WpStartMove;
      expect((move.row, move.column), (1, 3));
      await tester.pump(const Duration(milliseconds: 600));
      // One row up in the 0.9 plane: 0.9 x 111.
      expect(_rect(tester, 'music').top, closeTo(musicAt - 0.9 * 111, 8));
    });

    // up_visit_calendar_to_row0 r01-r03: held over People two rows up,
    // People went up out of the grid's top by Calendar's height and nothing
    // else moved, Photos included; after the drop People is at row 0 and the
    // rest two rows lower (drop_phone_on_people_up_r01).
    testWidgets('up onto a tile further up: it moves out of the grid top; the others stay (up_visit_calendar_to_row0)', (tester) async {
      final changes = await mutable(tester, from: [
        _p('people', 0, 0),
        _p('messaging', 0, 2, size: WpTileSize.small),
        _p('ie', 0, 3, size: WpTileSize.small),
        _p('mail', 1, 2, size: WpTileSize.small),
        _p('store', 1, 3, size: WpTileSize.small),
        _p('phone', 2, 0),
        _p('music', 2, 2, size: WpTileSize.small),
        _p('xbox', 2, 3, size: WpTileSize.small),
        _p('kids', 3, 2),
        _p('calendar', 4, 0),
        _p('photos', 6, 0, size: WpTileSize.wide),
      ]);
      controller.enter(const ValueKey('calendar'));
      await _settle(tester);
      final at = {for (final id in ['people', 'phone', 'mail', 'kids', 'photos']) id: _rect(tester, id).top};
      final gesture = await tester.startGesture(_rect(tester, 'calendar').center);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(Offset(0, -0.9 * 111 * 4 / 10));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));
      // Two rows up in the 0.9 plane: People's top above the grid's.
      expect(_rect(tester, 'people').top, closeTo(at['people']! - 2 * 0.9 * 111, 8));
      // Photos too: the rows Calendar leaves stay until release.
      for (final id in ['phone', 'mail', 'kids', 'photos']) {
        // Receded tiles float up to about 9 px; making room moves a row.
        expect(_rect(tester, id).top, closeTo(at[id]!, 12), reason: '$id stays');
      }
      await gesture.up();
      await tester.pump();
      final move = changes.single as WpStartMove;
      expect((move.row, move.column), (0, 0));
      controller.exit();
      await tester.pumpAndSettle();
      expect(_rect(tester, 'people').top, 56, reason: 'People at row 0');
      expect(_rect(tester, 'calendar').top, 56 + 2 * 111, reason: 'Calendar at row 2');
      expect(_rect(tester, 'phone').top, 56 + 4 * 111, reason: 'Phone two rows lower');
      // Calendar's old rows, now 6-7, held only Kid's Corner's lower half:
      // row 7 goes after release (provisional).
      expect(_rect(tester, 'photos').top, 56 + 7 * 111, reason: 'the emptied row removed after release');
    });

    testWidgets('an unapplied drop, and a cancel, put the others back', (tester) async {
      final changes = await mutable(tester, apply: false);
      var gesture = await replay(tester, dwellR01);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 650));
      expect(peopleY(tester), closeTo(peopleRow0, 8));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(changes, hasLength(1));
      expect(peopleY(tester), closeTo(peopleRow2, 8));

      gesture = await replay(tester, dwellR01);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 650));
      expect(peopleY(tester), closeTo(peopleRow0, 8));
      await gesture.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(changes, hasLength(1));
      expect(peopleY(tester), closeTo(peopleRow2, 8));
    });

    testWidgets('with reduced motion the others jump; no float', (tester) async {
      await mutable(tester, reduceMotion: true);
      final gesture = await replay(tester, dwellR01);
      await tester.pump(const Duration(milliseconds: 149));
      expect(peopleY(tester), closeTo(peopleRow2, 0.5));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(peopleY(tester), closeTo(peopleRow0, 0.5));
      await gesture.up();
      await tester.pump();
    });

    testWidgets('nothing makes room unless every placement is a keyed Start tile', (tester) async {
      await native(tester, [...start(), _p('u', 8, 0, keyed: false)], reduceMotion: false);
      final gesture = await replay(tester, dwellR01);
      // Frames at +150 ms (when it would start) and later.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 650));
      expect(peopleY(tester), closeTo(peopleRow2, 8));
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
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
