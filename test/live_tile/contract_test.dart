// Freeze A contract (#123): the data types are real; widgets are implemented
// in #130 and #131.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/motion_value.dart';
import 'package:wp_pivot_flutter/src/live_tile/scheduler.dart';
import 'package:wp_pivot_flutter/src/live_tile/tile_size.dart';
import 'package:wp_pivot_flutter/src/wp_tile_grid.dart';

Widget _face(BuildContext context, WpTileSize size) => const SizedBox();

const _image = AssetImage('x.png');

void main() {
  test('tile sizes span the measured grid cells', () {
    expect([for (final s in WpTileSize.values) (s.columnSpan, s.rowSpan)],
        [(1, 1), (2, 2), (4, 2)]);
  });

  test('template limits match the Windows Phone 8 tile data', () {
    expect(() => WpCycleTileContent(images: const []), throwsAssertionError);
    expect(() => WpCycleTileContent(images: List.filled(10, _image)),
        throwsAssertionError);
    expect(WpCycleTileContent(images: List.filled(9, _image)).images, hasLength(9));
    expect(() => WpIconicTileContent(icon: _face, count: 100), throwsAssertionError);
    expect(() => WpIconicTileContent(icon: _face, wideLines: const ['a', 'b', 'c', 'd']),
        throwsAssertionError);
    expect(() => WpNotificationQueueContent(base: _face, notifications: List.filled(6, _face)),
        throwsAssertionError);
    const flip = WpFlipTileContent(front: _face);
    expect(flip.back, isNull);
  });

  test('scheduler defaults are labelled provisional', () {
    const policy = WpLiveTileSchedulerPolicy();
    for (final value in [policy.maxConcurrent, policy.minInterval, policy.maxInterval]) {
      expect(value.provenance, WpMotionProvenance.provisional);
      expect(value.source, contains('#131'));
    }
  });

  test('controller jumpTo notifies once per change', () {
    final controller = WpLiveTileController();
    var notified = 0;
    controller.addListener(() => notified++);
    controller.jumpTo(0);
    controller.jumpTo(1);
    expect((controller.faceIndex, notified), (1, 1));
  });

  testWidgets('a placement key keeps a tile state across reordering', (tester) async {
    Widget grid(List<String> order) => Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 480,
            child: WpTileGrid(placements: [
              for (var i = 0; i < order.length; i++)
                WpTilePlacement(
                  key: ValueKey(order[i]),
                  row: 0,
                  column: i,
                  child: _Counter(label: order[i]),
                ),
            ]),
          ),
        );
    await tester.pumpWidget(grid(['a', 'b']));
    await tester.tap(find.text('a 0'));
    await tester.pump();
    await tester.pumpWidget(grid(['b', 'a']));
    expect(find.text('a 1'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter({required this.label});
  final String label;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => taps++),
        child: Text('${widget.label} $taps'),
      );
}
