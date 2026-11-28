import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';

SilverlightEasing _curve(String type, String mode, Map<String, dynamic> p) {
  final m = switch (mode) {
    'EaseIn' => SilverlightEasingMode.easeIn,
    'EaseOut' => SilverlightEasingMode.easeOut,
    _ => SilverlightEasingMode.easeInOut,
  };
  double d(String k) => (p[k] as num).toDouble();
  return switch (type) {
    'ExponentialEase' =>
      SilverlightEasing.exponential(exponent: d('Exponent'), mode: m),
    'PowerEase' => SilverlightEasing.power(power: d('Power'), mode: m),
    'QuadraticEase' => SilverlightEasing.quadratic(mode: m),
    'CubicEase' => SilverlightEasing.cubic(mode: m),
    'QuarticEase' => SilverlightEasing.quartic(mode: m),
    'QuinticEase' => SilverlightEasing.quintic(mode: m),
    'SineEase' => SilverlightEasing.sine(mode: m),
    'CircleEase' => SilverlightEasing.circle(mode: m),
    'BackEase' => SilverlightEasing.back(amplitude: d('Amplitude'), mode: m),
    'ElasticEase' => SilverlightEasing.elastic(
        oscillations: (p['Oscillations'] as num).toInt(),
        springiness: d('Springiness'),
        mode: m),
    'BounceEase' => SilverlightEasing.bounce(
        bounces: (p['Bounces'] as num).toInt(),
        bounciness: d('Bounciness'),
        mode: m),
    _ => throw ArgumentError(type),
  };
}

void main() {
  final vectors = jsonDecode(
    File('tools/wpfidelity/easing_vectors.json').readAsStringSync(),
  ) as List<dynamic>;

  test('Silverlight easing matches the shared Python vectors to 1e-9', () {
    var checked = 0;
    for (final raw in vectors) {
      final v = raw as Map<String, dynamic>;
      final curve = _curve(v['type'] as String, v['mode'] as String,
          v['params'] as Map<String, dynamic>);
      for (final point in v['points'] as List<dynamic>) {
        final t = (point[0] as num).toDouble();
        final expected = (point[1] as num).toDouble();
        // Curve.transform pins t=0 and t=1; compare the raw function too.
        final actual = curve.transformInternal(t);
        expect(actual, closeTo(expected, 1e-9),
            reason: '${v['type']} ${v['mode']} ${v['params']} t=$t');
        checked++;
      }
    }
    expect(checked, greaterThan(400));
  });

  test('cubic ease-out matches the emulator seek result (#70)', () {
    // Paused, seeked native storyboard: 0 to 100 over 1000 ms read 57.8125 at
    // 250 ms and 27.1000919342041 (float32) at 100 ms.
    const curve = SilverlightEasing.cubic();
    expect(curve.transform(0.25) * 100, closeTo(57.8125, 1e-9));
    // The native read is 9e-5 px above the analytic 27.1: the paused clock sat
    // about 0.4 microseconds past 100 ms (slope 243 px per unit time).
    expect(curve.transform(0.1) * 100, closeTo(27.1000919342041, 1e-3));
  });
}
