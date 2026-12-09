import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/wp_components.dart';
import 'package:wp_pivot_flutter/wp_pivot_flutter.dart';

void main() {
  test('Toolkit constants', () {
    expect(
        WpGestureThresholds.doubleTapTime, const Duration(milliseconds: 500));
    expect(WpGestureThresholds.doubleTapSlop, 3);
    expect(WpGestureThresholds.dragSensitivity, 12);
    expect(WpGestureThresholds.flickMaximumSpeed, 4000);
    expect(WpGestureThresholds.flickParkingSpeed, 80);
    expect(WpGestureThresholds.flickFriction, .2);
  });

  test('provisional thresholds match what the package uses today', () {
    expect(WpGestureThresholds.holdDuration, kLongPressTimeout);
    expect(
      WpGestureThresholds.flickVelocity,
      const PivotMotion().flingVelocity,
    );
  });

  test('flick stop time: ln(parking / v0) / ln(friction)', () {
    expect(WpGestureThresholds.flickStopTime(80), Duration.zero);
    expect(WpGestureThresholds.flickStopTime(-50), Duration.zero);
    // 400 px/s: ln(0.2) / ln(0.2) = 1 s.
    expect(
      WpGestureThresholds.flickStopTime(400),
      const Duration(seconds: 1),
    );
    // Capped at 4000 px/s: ln(80/4000)/ln(0.2) = 2.4307 s.
    final capped = WpGestureThresholds.flickStopTime(9000);
    expect(capped, WpGestureThresholds.flickStopTime(4000));
    expect(
      capped.inMicroseconds / 1e6,
      closeTo(math.log(80 / 4000) / math.log(.2), 1e-6),
    );
  });

  test('flick distance integrates v0 * friction^t to the stop', () {
    // 400 px/s for 1 s: 400 * (0.2 - 1) / ln 0.2 = 198.83 px.
    expect(
      WpGestureThresholds.flickDistance(400),
      closeTo(400 * -.8 / math.log(.2), 1e-3),
    );
    expect(
      WpGestureThresholds.flickDistance(-400),
      closeTo(-400 * -.8 / math.log(.2), 1e-3),
    );
    expect(WpGestureThresholds.flickDistance(60), 0);
    expect(
      WpGestureThresholds.flickDistance(9000),
      WpGestureThresholds.flickDistance(4000),
    );
  });
}
