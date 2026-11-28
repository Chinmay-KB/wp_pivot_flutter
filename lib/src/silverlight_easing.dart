import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Silverlight `EasingMode`.
enum SilverlightEasingMode { easeIn, easeOut, easeInOut }

/// Silverlight / WPF easing functions as Flutter [Curve]s, ported exactly.
///
/// Mirrors `tools/wpfidelity/wpfidelity/easing.py`; both are checked against
/// the shared vectors in `tools/wpfidelity/easing_vectors.json` to 1e-9.
/// Silverlight's default mode is [SilverlightEasingMode.easeOut].
class SilverlightEasing extends Curve {
  const SilverlightEasing.exponential({
    this.exponent = 2,
    this.mode = SilverlightEasingMode.easeOut,
  })  : _kind = _Kind.exponential,
        power = 0,
        amplitude = 0,
        oscillations = 0,
        springiness = 0,
        bounces = 0,
        bounciness = 0;

  const SilverlightEasing.power({
    this.power = 2,
    this.mode = SilverlightEasingMode.easeOut,
  })  : _kind = _Kind.power,
        exponent = 0,
        amplitude = 0,
        oscillations = 0,
        springiness = 0,
        bounces = 0,
        bounciness = 0;

  const SilverlightEasing.quadratic(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.quadratic, mode);
  const SilverlightEasing.cubic(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.cubic, mode);
  const SilverlightEasing.quartic(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.quartic, mode);
  const SilverlightEasing.quintic(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.quintic, mode);
  const SilverlightEasing.sine(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.sine, mode);
  const SilverlightEasing.circle(
      {SilverlightEasingMode mode = SilverlightEasingMode.easeOut})
      : this._simple(_Kind.circle, mode);

  const SilverlightEasing.back({
    this.amplitude = 1,
    this.mode = SilverlightEasingMode.easeOut,
  })  : _kind = _Kind.back,
        exponent = 0,
        power = 0,
        oscillations = 0,
        springiness = 0,
        bounces = 0,
        bounciness = 0;

  const SilverlightEasing.elastic({
    this.oscillations = 3,
    this.springiness = 3,
    this.mode = SilverlightEasingMode.easeOut,
  })  : _kind = _Kind.elastic,
        exponent = 0,
        power = 0,
        amplitude = 0,
        bounces = 0,
        bounciness = 0;

  const SilverlightEasing.bounce({
    this.bounces = 3,
    this.bounciness = 2,
    this.mode = SilverlightEasingMode.easeOut,
  })  : _kind = _Kind.bounce,
        exponent = 0,
        power = 0,
        amplitude = 0,
        oscillations = 0,
        springiness = 0;

  const SilverlightEasing._simple(this._kind, this.mode)
      : exponent = 0,
        power = 0,
        amplitude = 0,
        oscillations = 0,
        springiness = 0,
        bounces = 0,
        bounciness = 0;

  final _Kind _kind;
  final SilverlightEasingMode mode;
  final double exponent;
  final double power;
  final double amplitude;
  final int oscillations;
  final double springiness;
  final int bounces;
  final double bounciness;

  static bool _isZero(double x) => x.abs() < 2.2204460492503131e-15;

  double easeIn(double t) {
    switch (_kind) {
      case _Kind.exponential:
        return _isZero(exponent)
            ? t
            : (math.exp(exponent * t) - 1) / (math.exp(exponent) - 1);
      case _Kind.power:
        return math.pow(t, math.max(0.0, power)).toDouble();
      case _Kind.quadratic:
        return t * t;
      case _Kind.cubic:
        return t * t * t;
      case _Kind.quartic:
        return t * t * t * t;
      case _Kind.quintic:
        return t * t * t * t * t;
      case _Kind.sine:
        return 1 - math.sin(math.pi * 0.5 * (1 - t));
      case _Kind.circle:
        final c = t.clamp(0.0, 1.0);
        return 1 - math.sqrt(1 - c * c);
      case _Kind.back:
        final a = math.max(0.0, amplitude);
        return t * t * t - t * a * math.sin(math.pi * t);
      case _Kind.elastic:
        final osc = math.max(0, oscillations).toDouble();
        final spring = math.max(0.0, springiness);
        final expo = _isZero(spring)
            ? t
            : (math.exp(spring * t) - 1) / (math.exp(spring) - 1);
        return expo * math.sin((2 * math.pi * osc + math.pi * 0.5) * t);
      case _Kind.bounce:
        final n = math.max(0, bounces).toDouble();
        var b = bounciness;
        if (b < 1 || (b - 1).abs() < 2.2204460492503131e-15) b = 1.001;
        final pow = math.pow(b, n).toDouble();
        final oneMinus = 1 - b;
        final sumOfUnits = (1 - pow) / oneMinus + pow * 0.5;
        final unitAtT = t * sumOfUnits;
        final bounceAtT = math.log(-unitAtT * (1 - b) + 1) / math.log(b);
        final start = bounceAtT.floorToDouble();
        final end = start + 1;
        final startTime = (1 - math.pow(b, start)) / (oneMinus * sumOfUnits);
        final endTime = (1 - math.pow(b, end)) / (oneMinus * sumOfUnits);
        final midTime = (startTime + endTime) * 0.5;
        final relative = t - midTime;
        final radius = midTime - startTime;
        final amp = math.pow(1 / b, n - start).toDouble();
        return (-amp / (radius * radius)) *
            (relative - radius) *
            (relative + radius);
    }
  }

  @override
  double transformInternal(double t) {
    switch (mode) {
      case SilverlightEasingMode.easeIn:
        return easeIn(t);
      case SilverlightEasingMode.easeOut:
        return 1 - easeIn(1 - t);
      case SilverlightEasingMode.easeInOut:
        return t < 0.5
            ? easeIn(t * 2) * 0.5
            : (1 - easeIn((1 - t) * 2)) * 0.5 + 0.5;
    }
  }
}

enum _Kind {
  exponential,
  power,
  quadratic,
  cubic,
  quartic,
  quintic,
  sine,
  circle,
  back,
  elastic,
  bounce,
}
