import 'dart:math' as math;

import 'package:flutter/gestures.dart';

// Copyright (c) Microsoft Corporation. All rights reserved.
// The double-tap, drag and flick-physics values are from the Microsoft
// Windows Phone Toolkit (Common/InteractionHelper.cs,
// Primitives/LoopingSelector.cs, Common/PhysicsConstants.cs), distributed
// under the Microsoft Public License (MS-PL). See licenses/MS-PL.txt in the
// package source distribution.

/// Gesture thresholds shared by the Windows Phone components, in the
/// 480-wide reference space (Silverlight pixels).
///
/// The Toolkit's `GestureListener` defines no hold or flick thresholds of
/// its own: it forwards the gestures of the XNA `TouchPanel` (`Hold`,
/// `Flick`, `Tap`, `DoubleTap`, ...), whose thresholds are inside the
/// platform and undocumented (neither the Toolkit source nor the SDK's
/// `Microsoft.Xna.Framework.Input.Touch` reference states them). The values
/// marked "from the Toolkit" are the Toolkit's own constants; [holdDuration]
/// and [flickVelocity] are provisional, with their sources given.
///
/// Existing controls keep their own measured values
/// (`PivotMotion`, `WpPanoramaMotion`, `WpSliderGeometry`); these constants
/// are for new controls and apps.
abstract final class WpGestureThresholds {
  /// Two taps closer in time than this are a double tap. From the Toolkit
  /// (`InteractionHelper.SequentialClickThresholdInMilliseconds`, "the
  /// default double click value on Windows").
  static const doubleTapTime = Duration(milliseconds: 500);

  /// ... and closer than this in pixels. From the Toolkit
  /// (`SequentialClickThresholdInPixelsSquared` = 3 x 3).
  static const doubleTapSlop = 3.0;

  /// Finger travel before a manipulation counts as a drag. From the Toolkit
  /// (`LoopingSelector.DragSensitivity`, the only drag threshold it
  /// defines).
  static const dragSensitivity = 12.0;

  /// Flick physics: speeds above this are capped, in pixels per second.
  /// From the Toolkit (`MotionParameters.MaximumSpeed`, used by
  /// LoopingSelector and LongListSelector flicks).
  static const flickMaximumSpeed = 4000.0;

  /// Flick physics: the motion stops when its speed falls to this, in
  /// pixels per second. From the Toolkit (`MotionParameters.ParkingSpeed`).
  static const flickParkingSpeed = 80.0;

  /// Flick physics: the speed after one second is this fraction of the
  /// speed before it (`v = v0 * friction^t`, t in seconds). From the
  /// Toolkit (`MotionParameters.Friction`).
  static const flickFriction = 0.2;

  /// How long a press must last to be a hold. Provisional: XNA's `Hold`
  /// threshold is undocumented. This is Flutter's long-press timeout
  /// (500 ms), which `WpContextMenu` and `WpTile` use today; natively the
  /// WP8.1 app list's hold menu was seen to start about 0.7 s after the
  /// touch-down event was sent, input latency included.
  static const holdDuration = kLongPressTimeout;

  /// Release speed above which a swipe is a flick, in pixels per second.
  /// Provisional: XNA's `Flick` threshold is undocumented. This is the
  /// Pivot's own provisional value (`PivotMotion.flingVelocity`); the
  /// Panorama uses 700.
  static const flickVelocity = 500.0;

  /// Toolkit `PhysicsConstants.GetStopTime`: how long a flick at [speed]
  /// (pixels per second; capped at [flickMaximumSpeed]) takes to slow to
  /// [flickParkingSpeed]. Zero when it starts at or below that speed.
  static Duration flickStopTime(double speed) {
    final v = math.min(speed.abs(), flickMaximumSpeed);
    if (flickParkingSpeed >= v) return Duration.zero;
    final seconds = math.log(flickParkingSpeed / v) / math.log(flickFriction);
    return Duration(microseconds: (seconds * 1e6).round());
  }

  /// Toolkit `PhysicsConstants.GetStopPoint`: how far a flick at [speed]
  /// travels before it stops, in pixels, with the sign of [speed]:
  /// `v0 * (friction^t - 1) / ln(friction)` at the stop time.
  static double flickDistance(double speed) {
    final v = math.min(speed.abs(), flickMaximumSpeed);
    final t = flickStopTime(v).inMicroseconds / 1e6;
    final r = v * (math.pow(flickFriction, t) - 1) / math.log(flickFriction);
    return speed.isNegative ? -r : r;
  }
}
