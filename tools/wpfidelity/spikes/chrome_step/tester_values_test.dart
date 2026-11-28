// #86: the same tap-and-step sequence under `flutter test`, for comparison
// with the headless Chrome values. Run:
//   flutter test tools/wpfidelity/spikes/chrome_step/tester_values_test.dart
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

void main() {
  testWidgets('thumb values at the spike step times', (tester) async {
    tester.view.physicalSize = const Size(480, 800);
    tester.view.devicePixelRatio = 1;
    final on = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(
      home: Material(
        color: Colors.black,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 144, 12, 0),
          child: ValueListenableBuilder<bool>(
            valueListenable: on,
            builder: (context, v, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WpToggleSwitch(value: v, header: 'Wi-Fi', onChanged: (n) => on.value = n),
              ],
            ),
          ),
        ),
      ),
    ));
    final gesture = await tester.startGesture(const Offset(382, 167));
    await gesture.up();
    final values = <double>[];
    double thumb() => (tester.widget<CustomPaint>(find.byKey(WpToggleSwitch.trackKey)).painter! as ToggleTrackPainter).thumbRect.left;
    const steps = [0.0, 1000 / 60, 2000 / 60, 50.0, 4000 / 60, 100.0];
    var now = 0.0;
    for (final t in steps) {
      await tester.pump(Duration(microseconds: ((t - now) * 1000).round()));
      now = t;
      values.add(thumb());
    }
    // ignore: avoid_print
    print('TESTER_VALUES $values');
  });
}
