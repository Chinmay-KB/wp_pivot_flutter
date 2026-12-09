// WpSwivelTransition and the storyboard evaluator: the Toolkit's Swivel*
// storyboards (keyframes, easing, opacity steps) and the projection.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_pivot_flutter/src/silverlight_easing.dart';
import 'package:wp_pivot_flutter/src/wp_storyboard.dart';
import 'package:wp_pivot_flutter/src/wp_swivel_transition.dart';
import 'package:wp_pivot_flutter/src/wp_toolkit_transitions.dart';

const _ms = Duration(milliseconds: 1);

double _expo(double exponent, SilverlightEasingMode mode, double t) =>
    SilverlightEasing.exponential(exponent: exponent, mode: mode).transform(t);

// The pose matrix is T(centre)·P·R·T(−centre): rows 2 and 3 are free of the
// translations. Row 2 is (0, sin, cos, ·) and row 3 is (0, p·sin, p·cos, 1).
double _perspective(Matrix4 m) =>
    m.entry(3, 2) * m.entry(2, 2) + m.entry(3, 1) * m.entry(2, 1);

double _rotationDegrees(Matrix4 m) =>
    math.atan2(m.entry(2, 1), m.entry(2, 2)) * 180 / math.pi;

void main() {
  group('WpKeyframeTrack', () {
    test('a keyframe curve eases the segment ending at it; hold after', () {
      const track = WpKeyframeTrack(<WpKeyframe>[
        WpKeyframe(0, 0),
        WpKeyframe(100, 10),
        WpKeyframe(200, 20, Curves.easeIn),
      ]);
      expect(track.valueAt(_ms * -5), 0);
      expect(track.valueAt(_ms * 50), closeTo(5, 1e-9)); // linear
      expect(track.valueAt(_ms * 150),
          closeTo(10 + 10 * Curves.easeIn.transform(0.5), 1e-9));
      expect(track.valueAt(_ms * 900), 20);
      expect(track.duration, _ms * 200);
    });

    test('a single keyframe is a constant', () {
      const track = WpKeyframeTrack(<WpKeyframe>[WpKeyframe(0, 1)]);
      expect(track.valueAt(Duration.zero), 1);
      expect(track.valueAt(_ms * 300), 1);
    });
  });

  group('WpSwivelMotion (Toolkit storyboards)', () {
    test('durations: 350 ms in, 250 ms out', () {
      for (final mode in [
        WpSwivelMode.forwardIn,
        WpSwivelMode.backwardIn,
        WpSwivelMode.fullScreenIn,
      ]) {
        expect(WpSwivelMotion.duration(mode), _ms * 350, reason: '$mode');
      }
      for (final mode in [
        WpSwivelMode.forwardOut,
        WpSwivelMode.backwardOut,
        WpSwivelMode.fullScreenOut,
      ]) {
        expect(WpSwivelMotion.duration(mode), _ms * 250, reason: '$mode');
      }
    });

    test('backwardIn: hidden turning -45 → -30, then settles', () {
      const m = WpSwivelMode.backwardIn;
      var p = WpSwivelMotion.pose(m, Duration.zero);
      expect(p.rotationX, -45);
      expect(p.opacity, 0);
      p = WpSwivelMotion.pose(m, _ms * 100);
      expect(p.rotationX, closeTo(-37.5, 1e-9)); // linear
      expect(p.opacity, 0);
      p = WpSwivelMotion.pose(m, _ms * 200);
      expect(p.rotationX, closeTo(-30, 1e-9));
      expect(p.opacity, 0);
      expect(WpSwivelMotion.pose(m, _ms * 205).opacity, closeTo(0.5, 1e-9));
      expect(WpSwivelMotion.pose(m, _ms * 210).opacity, 1);
      expect(
        WpSwivelMotion.pose(m, _ms * 275).rotationX,
        closeTo(-30 + 30 * _expo(6, SilverlightEasingMode.easeOut, 0.5), 1e-9),
      );
      p = WpSwivelMotion.pose(m, _ms * 350);
      expect(p.rotationX, 0);
      expect(p.opacity, 1);
    });

    test('backwardOut: 0 → 60 exponential-6 in, vanishes at 240-250 ms', () {
      const m = WpSwivelMode.backwardOut;
      expect(
        WpSwivelMotion.pose(m, _ms * 125).rotationX,
        closeTo(60 * _expo(6, SilverlightEasingMode.easeIn, 0.5), 1e-9),
      );
      expect(WpSwivelMotion.pose(m, _ms * 240).opacity, 1);
      expect(WpSwivelMotion.pose(m, _ms * 245).opacity, closeTo(0.5, 1e-9));
      final end = WpSwivelMotion.pose(m, _ms * 250);
      expect(end.rotationX, 60);
      expect(end.opacity, 0);
    });

    test('forward and full-screen modes', () {
      expect(WpSwivelMotion.pose(WpSwivelMode.forwardIn, Duration.zero),
          (rotationX: -45.0, opacity: 1.0));
      expect(
        WpSwivelMotion.pose(WpSwivelMode.forwardIn, _ms * 175).rotationX,
        closeTo(-45 + 45 * _expo(6, SilverlightEasingMode.easeOut, 0.5), 1e-9),
      );
      expect(
        WpSwivelMotion.pose(WpSwivelMode.forwardOut, _ms * 125).rotationX,
        closeTo(90 * _expo(15, SilverlightEasingMode.easeIn, 0.5), 1e-9),
      );
      expect(WpSwivelMotion.pose(WpSwivelMode.forwardOut, _ms * 250),
          (rotationX: 90.0, opacity: 0.0));
      expect(WpSwivelMotion.pose(WpSwivelMode.fullScreenIn, Duration.zero),
          (rotationX: -30.0, opacity: 1.0));
      expect(
        WpSwivelMotion.pose(WpSwivelMode.fullScreenOut, _ms * 125).rotationX,
        closeTo(30 * _expo(1, SilverlightEasingMode.easeIn, 0.5), 1e-9),
      );
    });
  });

  group('WpSwivelTransition', () {
    Future<void> pumpAt(
      WidgetTester tester,
      WpSwivelMode mode,
      double progress, {
      bool reduceMotion = false,
      double width = 480,
    }) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          disableAnimations: reduceMotion,
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: WpSwivelTransition(
            animation: AlwaysStoppedAnimation<double>(progress),
            mode: mode,
            child: SizedBox(width: width, height: 200),
          ),
        ),
      ));
    }

    Matrix4 transform(WidgetTester tester) => tester
        .renderObject<WpRenderStoryboardTransform>(
            find.byKey(WpSwivelTransition.transformKey))
        .effectiveTransform;

    double opacity(WidgetTester tester) => tester
        .widget<Opacity>(find.descendant(
            of: find.byType(WpSwivelTransition),
            matching: find.byType(Opacity)))
        .opacity;

    testWidgets('progress maps linearly onto the storyboard', (tester) async {
      // 0.5 of backwardOut is 125 ms.
      await pumpAt(tester, WpSwivelMode.backwardOut, 0.5);
      expect(
        _rotationDegrees(transform(tester)),
        closeTo(60 * _expo(6, SilverlightEasingMode.easeIn, 0.5), 1e-6),
      );
      expect(opacity(tester), 1);
      // 100/350 of backwardIn: hidden, and so ignoring pointers.
      await pumpAt(tester, WpSwivelMode.backwardIn, 100 / 350);
      expect(opacity(tester), 0);
      expect(
        tester
            .widget<IgnorePointer>(find
                .descendant(
                    of: find.byType(WpSwivelTransition),
                    matching: find.byType(IgnorePointer))
                .first)
            .ignoring,
        isTrue,
      );
    });

    testWidgets(
        'positive RotationX draws the bottom edge larger, as '
        'WpTiltEffect maps the Toolkit tilt', (tester) async {
      await pumpAt(tester, WpSwivelMode.backwardOut, 0.9);
      final m = transform(tester);
      // Projected width of the box's 480-wide top (y = 0) and bottom
      // (y = 200) edges.
      double projectedWidth(double y) {
        double x(double px) {
          final tx = m.entry(0, 0) * px + m.entry(0, 1) * y + m.entry(0, 3);
          final w = m.entry(3, 0) * px + m.entry(3, 1) * y + m.entry(3, 3);
          return tx / w;
        }

        return x(480) - x(0);
      }

      expect(projectedWidth(200), greaterThan(projectedWidth(0)));
      // Perspective -0.001, as WpTiltEffect.
      expect(_perspective(m), closeTo(-0.001, 1e-12));
    });

    testWidgets('perspective depth scales with the width', (tester) async {
      await pumpAt(tester, WpSwivelMode.backwardOut, 0.9, width: 960);
      expect(_perspective(transform(tester)), closeTo(-0.0005, 1e-12));
    });

    testWidgets('reduced motion: no turn; in shows, out hides', (tester) async {
      await pumpAt(tester, WpSwivelMode.backwardIn, 0.1, reduceMotion: true);
      expect(opacity(tester), 1);
      expect(transform(tester), Matrix4.identity());
      await pumpAt(tester, WpSwivelMode.backwardOut, 0.1, reduceMotion: true);
      expect(opacity(tester), 0);
      expect(transform(tester), Matrix4.identity());
    });
  });
}
