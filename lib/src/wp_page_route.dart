import 'package:flutter/widgets.dart';

import 'silverlight_easing.dart';
import 'wp_staggered_scene_transition.dart';
import 'wp_storyboard.dart';
import 'wp_toolkit_transitions.dart';

// Sources:
// - TK: Windows Phone Toolkit `TransitionFrame` (TransitionFrame.cs; WP8
//   build 4.2013.8.16) and its transition storyboards, Copyright (c)
//   Microsoft Corporation, distributed under the Microsoft Public License
//   (MS-PL). See licenses/MS-PL.txt in the package source distribution.
//   The frame plays the old page's out storyboard (Forward on a push,
//   Backward on a pop) while the new page waits at opacity 0; when it ends
//   the old page is collapsed and the new page plays its in storyboard.
// - SDK: WP8.1 `ContinuumNavigationTransitionInfo` (windows.ui.xaml.media.
//   animation.idl and its docs): an exit element on the old page "flies
//   between pages", an entrance element on the new page receives it. The
//   SDK has no timings for it and the Toolkit has no continuum, so
//   [WpContinuumMotion] is an assumption throughout.

/// Which way [WpPageTransition.slide] moves pages on a forward navigation.
enum WpSlideDirection { up, down, left, right }

/// The four storyboards a page plays, as a Toolkit page declares with
/// `NavigationInTransition` and `NavigationOutTransition`.
///
/// On a push the page below plays [forwardOut], then the new page plays
/// [forwardIn]. On a pop the page leaving plays [backwardOut], then the page
/// below plays [backwardIn]. A missing storyboard is no motion: a page
/// without an "out" vanishes at once, and one without an "in" appears at
/// once (TK `TransitionFrame`).
@immutable
class WpPageTransition {
  const WpPageTransition({
    this.forwardIn,
    this.forwardOut,
    this.backwardIn,
    this.backwardOut,
    this.continuumElements = false,
    this.featherElements = false,
  });

  final WpToolkitStoryboard? forwardIn;
  final WpToolkitStoryboard? forwardOut;
  final WpToolkitStoryboard? backwardIn;
  final WpToolkitStoryboard? backwardOut;

  /// Whether [WpContinuumElement]s on the page fly between pages.
  final bool continuumElements;

  /// Whether [WpTurnstileFeatherElement]s on the page turn one after
  /// another, as [WpPageTransition.turnstileFeather].
  final bool featherElements;

  /// The Toolkit `TurnstileTransition`: pages turn about their left edge,
  /// entering from -80° (forward) or 50° (backward) over 350 ms and leaving
  /// to 50° (forward) or -80° (backward) over 250 ms.
  static const turnstile = WpPageTransition(
    forwardIn: WpToolkitStoryboards.turnstileForwardIn,
    forwardOut: WpToolkitStoryboards.turnstileForwardOut,
    backwardIn: WpToolkitStoryboards.turnstileBackwardIn,
    backwardOut: WpToolkitStoryboards.turnstileBackwardOut,
  );

  /// The turnstile with its items turning one after another (the Toolkit's
  /// `TurnstileFeatherTransition`): each [WpTurnstileFeatherElement] turns
  /// with [WpStaggeredSceneTransition], in its order, while the page itself
  /// only appears and vanishes. The slots are those of [turnstile]; the
  /// feather's own timing is [WpStaggeredSceneTransition]'s. Provisional.
  static const turnstileFeather = WpPageTransition(
    forwardIn: WpContinuumMotion.pageIn,
    forwardOut: WpContinuumMotion.pageOut,
    backwardIn: WpContinuumMotion.pageIn,
    backwardOut: WpContinuumMotion.pageOut,
    featherElements: true,
  );

  /// The Toolkit `SwivelTransition`: pages turn about their horizontal
  /// centre line.
  static const swivel = WpPageTransition(
    forwardIn: WpToolkitStoryboards.swivelForwardIn,
    forwardOut: WpToolkitStoryboards.swivelForwardOut,
    backwardIn: WpToolkitStoryboards.swivelBackwardIn,
    backwardOut: WpToolkitStoryboards.swivelBackwardOut,
  );

  /// The Toolkit `SlideTransition`: on a push both pages move toward
  /// [direction] (the old one sliding out and fading, the new one sliding in
  /// from 200 pixels away); a pop moves them back the other way.
  static WpPageTransition slide(WpSlideDirection direction) {
    switch (direction) {
      case WpSlideDirection.up:
        return WpPageTransition(
          forwardIn: WpToolkitStoryboards.slideUpFadeIn,
          forwardOut: WpToolkitStoryboards.slideUpFadeOut,
          backwardIn: WpToolkitStoryboards.slideDownFadeIn,
          backwardOut: WpToolkitStoryboards.slideDownFadeOut,
        );
      case WpSlideDirection.down:
        return WpPageTransition(
          forwardIn: WpToolkitStoryboards.slideDownFadeIn,
          forwardOut: WpToolkitStoryboards.slideDownFadeOut,
          backwardIn: WpToolkitStoryboards.slideUpFadeIn,
          backwardOut: WpToolkitStoryboards.slideUpFadeOut,
        );
      case WpSlideDirection.left:
        return WpPageTransition(
          forwardIn: WpToolkitStoryboards.slideLeftFadeIn,
          forwardOut: WpToolkitStoryboards.slideLeftFadeOut,
          backwardIn: WpToolkitStoryboards.slideRightFadeIn,
          backwardOut: WpToolkitStoryboards.slideRightFadeOut,
        );
      case WpSlideDirection.right:
        return WpPageTransition(
          forwardIn: WpToolkitStoryboards.slideRightFadeIn,
          forwardOut: WpToolkitStoryboards.slideRightFadeOut,
          backwardIn: WpToolkitStoryboards.slideLeftFadeIn,
          backwardOut: WpToolkitStoryboards.slideLeftFadeOut,
        );
    }
  }

  /// The Toolkit `RotateTransition`, 90°: a push turns pages clockwise, a
  /// pop anticlockwise. Use the constructor with
  /// [WpToolkitStoryboards.rotateIn180Clockwise] and the like for the other
  /// modes.
  static final rotate = WpPageTransition(
    forwardIn: WpToolkitStoryboards.rotateIn90Clockwise,
    forwardOut: WpToolkitStoryboards.rotateOut90Clockwise,
    backwardIn: WpToolkitStoryboards.rotateIn90Counterclockwise,
    backwardOut: WpToolkitStoryboards.rotateOut90Counterclockwise,
  );

  /// The Toolkit `RollTransition` as the "out" both ways. Roll has no "in"
  /// (it ends turned 90°), so arriving pages appear at once.
  static const roll = WpPageTransition(
    forwardOut: WpToolkitStoryboards.roll,
    backwardOut: WpToolkitStoryboards.roll,
  );

  /// WP8.1's continuum (`ContinuumNavigationTransitionInfo`): the page's
  /// [WpContinuumElement]s fly between pages. Provisional throughout: see
  /// [WpContinuumMotion].
  static const continuum = WpPageTransition(
    forwardIn: WpContinuumMotion.pageIn,
    forwardOut: WpContinuumMotion.pageOut,
    backwardIn: WpContinuumMotion.pageIn,
    backwardOut: WpContinuumMotion.pageOut,
    continuumElements: true,
  );

  static Duration _length(WpToolkitStoryboard? storyboard) =>
      storyboard?.duration ?? Duration.zero;

  /// A push: the out slot, then [forwardIn].
  Duration get pushDuration => _length(forwardOut) + _length(forwardIn);

  /// A pop: [backwardOut], then the in slot.
  Duration get popDuration => _length(backwardOut) + _length(backwardIn);
}

/// The motion of [WpPageTransition.continuum] and [WpContinuumElement].
///
/// Provisional: an assumption, not a measurement. The WP8.1 SDK names the
/// parts (an exit element that flies between pages, an entrance element
/// that receives it) but its motion is built into the platform, and the
/// Toolkit has no continuum. The rest of each page simply vanishes and
/// appears as Toolkit "out"s and "in"s do.
abstract final class WpContinuumMotion {
  static const _easeOut6 = SilverlightEasing.exponential(exponent: 6);
  static const _easeIn6 = SilverlightEasing.exponential(
    exponent: 6,
    mode: SilverlightEasingMode.easeIn,
  );

  /// The page: still, then gone over 240-250 ms.
  static const pageOut = WpToolkitStoryboard(
    name: 'ContinuumPageOut',
    opacity: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 1),
      WpKeyframe(240, 1),
      WpKeyframe(250, 0),
    ]),
    leaves: true,
  );

  /// The page: shown within 10 ms, then still for 350 ms.
  static const pageIn = WpToolkitStoryboard(
    name: 'ContinuumPageIn',
    opacity: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(10, 1),
      WpKeyframe(350, 1),
    ]),
  );

  /// The exit element falls away down and to the right, accelerating.
  static const exitOut = WpToolkitStoryboard(
    name: 'ContinuumExitOut',
    translateX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 40, _easeIn6),
    ]),
    translateY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 140, _easeIn6),
    ]),
    leaves: true,
  );

  /// The exit element returns when its page comes back.
  static const exitReturn = WpToolkitStoryboard(
    name: 'ContinuumExitReturn',
    translateX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 40),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    translateY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 140),
      WpKeyframe(350, 0, _easeOut6),
    ]),
  );

  /// The entrance element rises into place from below and to the left.
  static const entranceIn = WpToolkitStoryboard(
    name: 'ContinuumEntranceIn',
    translateX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, -30),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    translateY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 40),
      WpKeyframe(350, 0, _easeOut6),
    ]),
  );

  /// The entrance element drops back as its page leaves.
  static const entranceOut = WpToolkitStoryboard(
    name: 'ContinuumEntranceOut',
    translateX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, -30, _easeIn6),
    ]),
    translateY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 40, _easeIn6),
    ]),
    leaves: true,
  );
}

/// The part a [WpContinuumElement] plays.
enum WpContinuumRole {
  /// On the page being left: the element the user tapped
  /// (`ContinuumNavigationTransitionInfo.IsExitElement`).
  exit,

  /// On the page arriving: the element that receives it, usually the title
  /// (`ContinuumNavigationTransitionInfo.IsEntranceElement`).
  entrance,
}

/// Marks an element that flies between pages under
/// [WpPageTransition.continuum].
///
/// An [WpContinuumRole.exit] element moves when the page pushed over its
/// page has a continuum transition; an [WpContinuumRole.entrance] element
/// moves when its own page has one. Outside a [WpPageRoute] it is just
/// [child].
class WpContinuumElement extends StatelessWidget {
  const WpContinuumElement({
    super.key,
    required this.role,
    required this.child,
  });

  final WpContinuumRole role;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_WpPagePhaseScope>();
    if (scope == null) return child;
    final WpToolkitStoryboard? storyboard;
    final Duration elapsed;
    switch (role) {
      case WpContinuumRole.exit:
        (storyboard, elapsed) = switch (scope.covered) {
          _ when !scope.coveredContinuum => (null, Duration.zero),
          (_WpPhase.forwardOut, final t, _) => (WpContinuumMotion.exitOut, t),
          (_WpPhase.backwardIn, final t, _) => (
              WpContinuumMotion.exitReturn,
              t
            ),
          _ => (null, Duration.zero),
        };
      case WpContinuumRole.entrance:
        (storyboard, elapsed) = switch (scope.own) {
          _ when !scope.ownContinuum => (null, Duration.zero),
          (_WpPhase.forwardIn, final t, _) => (WpContinuumMotion.entranceIn, t),
          (_WpPhase.backwardOut, final t, _) => (
              WpContinuumMotion.entranceOut,
              t
            ),
          _ => (null, Duration.zero),
        };
    }
    var pose = WpStoryboardPose.rest;
    if (storyboard != null && !scope.reduceMotion) {
      final at = storyboard.poseAt(elapsed);
      // The page carries the opacity; the element only moves.
      pose = WpStoryboardPose(
          translateX: at.translateX, translateY: at.translateY);
    }
    return WpStoryboardPoseView(pose: pose, child: child);
  }
}

/// An item that turns in its [order] under
/// [WpPageTransition.turnstileFeather], with [WpStaggeredSceneTransition].
///
/// Order 0 leaves first and arrives last. Outside a [WpPageRoute] with a
/// feathered transition it is just [child].
class WpTurnstileFeatherElement extends StatelessWidget {
  const WpTurnstileFeatherElement({
    super.key,
    required this.order,
    required this.maxOrder,
    required this.child,
  }) : assert(order >= 0 && order <= maxOrder);

  final int order;
  final int maxOrder;
  final Widget child;

  /// The share of the slot between two adjacent items' starts.
  static double staggerFor(int maxOrder) =>
      maxOrder == 0 ? 0 : (0.4 / maxOrder).clamp(0.0, 0.08);

  @override
  Widget build(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_WpPagePhaseScope>();
    if (scope == null || !scope.feather) return child;
    // The page is hidden outside its slots; inside one, this item is.
    final (direction, phase) = switch ((scope.own, scope.covered)) {
      ((_WpPhase.forwardIn || _WpPhase.backwardIn, _, _) && final own, _) => (
          WpSceneTransitionDirection.enter,
          own
        ),
      ((_WpPhase.backwardOut, _, _) && final own, _) => (
          WpSceneTransitionDirection.exit,
          own
        ),
      (_, (_WpPhase.forwardOut, _, _) && final covered) => (
          WpSceneTransitionDirection.exit,
          covered
        ),
      (_, (_WpPhase.backwardIn, _, _) && final covered) => (
          WpSceneTransitionDirection.enter,
          covered
        ),
      _ => (WpSceneTransitionDirection.exit, _rest),
    };
    final (kind, elapsed, length) = phase;
    // At rest: an exit that has not started.
    final progress = kind == _WpPhase.rest || scope.reduceMotion
        ? (direction == WpSceneTransitionDirection.exit ? 0.0 : 1.0)
        : length == Duration.zero
            ? 1.0
            : (elapsed.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0);
    return WpStaggeredSceneTransition(
      animation: AlwaysStoppedAnimation<double>(progress),
      order: order.toDouble(),
      maxOrder: maxOrder.toDouble(),
      staggerFraction: staggerFor(maxOrder),
      direction: direction,
      alignment: Alignment.centerLeft,
      child: child,
    );
  }
}

enum _WpPhase { rest, hidden, forwardIn, forwardOut, backwardIn, backwardOut }

/// A phase, the time into it and the length of its storyboard.
typedef _WpPhaseAt = (_WpPhase, Duration, Duration);

const _WpPhaseAt _rest = (_WpPhase.rest, Duration.zero, Duration.zero);
const _WpPhaseAt _hidden = (_WpPhase.hidden, Duration.zero, Duration.zero);

class _WpPagePhaseScope extends InheritedWidget {
  const _WpPagePhaseScope({
    required this.own,
    required this.covered,
    required this.ownContinuum,
    required this.coveredContinuum,
    required this.feather,
    required this.reduceMotion,
    required super.child,
  });

  final _WpPhaseAt own;
  final _WpPhaseAt covered;

  /// Whether this page's transition is a continuum (its entrance element
  /// moves).
  final bool ownContinuum;

  /// Whether the page above's transition is a continuum (this page's exit
  /// element moves).
  final bool coveredContinuum;
  final bool feather;
  final bool reduceMotion;

  @override
  bool updateShouldNotify(_WpPagePhaseScope oldWidget) =>
      own != oldWidget.own ||
      covered != oldWidget.covered ||
      ownContinuum != oldWidget.ownContinuum ||
      coveredContinuum != oldWidget.coveredContinuum ||
      feather != oldWidget.feather ||
      reduceMotion != oldWidget.reduceMotion;
}

/// A page route with Windows Phone Toolkit page transitions.
///
/// The page plays [transition] as the Toolkit's `TransitionFrame` plays a
/// page's `NavigationInTransition` and `NavigationOutTransition`: on a push
/// the page below plays its own forward "out", then this page its forward
/// "in"; on a pop this page plays its backward "out", then the page below
/// its backward "in". Each page uses its own [WpPageTransition], so pages
/// can differ.
///
/// Only a [WpPageRoute] below plays an "out" (or an "in" when uncovered);
/// any other route (a `MaterialPageRoute` from `MaterialApp.home`, a dialog)
/// stays still, and the new page then starts its "in" at once. A dialog over
/// a [WpPageRoute], such as `showWpMessageBox`, leaves the page still.
///
/// Timing. A push lasts this page's [WpPageTransition.pushDuration]: its
/// own forward "out" length is the slot for the page below, then its
/// forward "in". Flutter fixes that length before the route learns which
/// page is below. The "in" starts as soon as the page below has played its
/// own "out", so a shorter "out" leaves no blank screen; the route then
/// stays busy for the rest of the slot with the page at rest. A longer
/// "out" is cut off when the slot ends, as the Toolkit collapses the old
/// page then. A pop is timed when it starts, with the page below known: this
/// page's backward "out", then the page below's own backward "in".
///
/// Reduced motion ([MediaQuery.disableAnimations]) switches pages at once.
class WpPageRoute<T> extends PageRoute<T> {
  WpPageRoute({
    required this.builder,
    this.transition = WpPageTransition.turnstile,
    this.maintainState = true,
    super.settings,
    super.fullscreenDialog,
  });

  final WidgetBuilder builder;
  final WpPageTransition transition;

  @override
  final bool maintainState;

  WpPageRoute<dynamic>? _below;
  WpPageRoute<dynamic>? _above;

  /// The length of the pop being played: set in [didPop].
  Duration? _popLength;

  /// When, in a push, this page's forward in starts: once the page below
  /// has played its forward out, but no later than this page's own out
  /// slot.
  Duration get _inStart {
    final below = _below;
    if (below == null) return Duration.zero;
    final slot = WpPageTransition._length(transition.forwardOut);
    final out = WpPageTransition._length(below.transition.forwardOut);
    return out < slot ? out : slot;
  }

  bool get _reduceMotion {
    final navigator = this.navigator;
    return navigator != null &&
        (MediaQuery.maybeOf(navigator.context)?.disableAnimations ?? false);
  }

  @override
  Duration get transitionDuration =>
      _reduceMotion ? Duration.zero : transition.pushDuration;

  @override
  Duration get reverseTransitionDuration =>
      _reduceMotion ? Duration.zero : transition.popDuration;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is WpPageRoute;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      previousRoute is WpPageRoute;

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    _below = previousRoute is WpPageRoute ? previousRoute : null;
  }

  @override
  bool didPop(T? result) {
    // The page below is known now: give it its own backward in.
    final controller = this.controller;
    if (controller != null && !_reduceMotion) {
      final length = WpPageTransition._length(transition.backwardOut) +
          WpPageTransition._length(_below?.transition.backwardIn);
      _popLength = length;
      controller.reverseDuration = length;
    }
    return super.didPop(result);
  }

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    super.didChangeNext(nextRoute);
    // Kept after the page above is popped: its pop is still being played.
    if (nextRoute is WpPageRoute) _above = nextRoute;
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    super.didPopNext(nextRoute);
    if (nextRoute is WpPageRoute) _above = nextRoute;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  /// This page's phase on its own route animation.
  _WpPhaseAt _ownPhase(Animation<double> animation) {
    final value = animation.value.clamp(0.0, 1.0);
    switch (animation.status) {
      case AnimationStatus.completed:
        return _rest;
      case AnimationStatus.forward:
        final elapsed = transition.pushDuration * value;
        final start = _inStart;
        if (elapsed < start) return _hidden;
        final storyboard = transition.forwardIn;
        if (storyboard == null) return _rest;
        return (_WpPhase.forwardIn, elapsed - start, storyboard.duration);
      case AnimationStatus.reverse:
      case AnimationStatus.dismissed:
        final storyboard = transition.backwardOut;
        if (storyboard == null) return _hidden;
        final elapsed = (_popLength ?? transition.popDuration) * (1 - value);
        if (elapsed >= storyboard.duration) return _hidden;
        return (_WpPhase.backwardOut, elapsed, storyboard.duration);
    }
  }

  /// This page's phase while a [WpPageRoute] above it comes or goes.
  _WpPhaseAt _coveredPhase(Animation<double> secondary) {
    final above = _above;
    final value = secondary.value.clamp(0.0, 1.0);
    if (above == null || value == 0) return _rest;
    final next = above.transition;
    switch (secondary.status) {
      case AnimationStatus.forward:
      case AnimationStatus.completed:
        final elapsed = next.pushDuration * value;
        final storyboard = transition.forwardOut;
        if (elapsed >= above._inStart || storyboard == null) return _hidden;
        return (_WpPhase.forwardOut, elapsed, storyboard.duration);
      case AnimationStatus.reverse:
      case AnimationStatus.dismissed:
        final elapsed = (above._popLength ?? next.popDuration) * (1 - value);
        final start = WpPageTransition._length(next.backwardOut);
        if (elapsed < start) return _hidden;
        final storyboard = transition.backwardIn;
        if (storyboard == null) return _rest;
        return (_WpPhase.backwardIn, elapsed - start, storyboard.duration);
    }
  }

  WpToolkitStoryboard? _storyboard(_WpPhase phase) {
    switch (phase) {
      case _WpPhase.forwardIn:
        return transition.forwardIn;
      case _WpPhase.forwardOut:
        return transition.forwardOut;
      case _WpPhase.backwardIn:
        return transition.backwardIn;
      case _WpPhase.backwardOut:
        return transition.backwardOut;
      case _WpPhase.rest:
      case _WpPhase.hidden:
        return null;
    }
  }

  /// The pose of [phase] and its centre of rotation.
  (WpStoryboardPose, Offset) _pose(_WpPhaseAt phase, bool reduceMotion) {
    const centre = Offset(0.5, 0.5);
    const gone = WpStoryboardPose(opacity: 0);
    final (kind, elapsed, _) = phase;
    if (kind == _WpPhase.rest) return (WpStoryboardPose.rest, centre);
    if (kind == _WpPhase.hidden) return (gone, centre);
    final storyboard = _storyboard(kind)!;
    if (reduceMotion) {
      return (storyboard.leaves ? gone : WpStoryboardPose.rest, centre);
    }
    return (storyboard.poseAt(elapsed), storyboard.centerOfRotation);
  }

  /// [child] in [phase]'s pose. Always the same widgets, so the page keeps
  /// its state as phases change.
  Widget _posed(
    Key key,
    _WpPhaseAt phase,
    bool reduceMotion,
    Widget child,
  ) {
    final (pose, centre) = _pose(phase, reduceMotion);
    return WpStoryboardPoseView(
      key: key,
      pose: pose,
      centerOfRotation: centre,
      child: child,
    );
  }

  /// Keys of the two [WpStoryboardPoseView] layers, for tests and
  /// measurement: the outer follows this route's animation, the inner the
  /// route above.
  @visibleForTesting
  static const ownKey = ValueKey<String>('wp-page-own');
  @visibleForTesting
  static const coveredKey = ValueKey<String>('wp-page-covered');

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final own = _ownPhase(animation);
        final covered = _coveredPhase(secondaryAnimation);
        return _WpPagePhaseScope(
          own: own,
          covered: covered,
          ownContinuum: transition.continuumElements,
          coveredContinuum: _above?.transition.continuumElements ?? false,
          feather: transition.featherElements,
          reduceMotion: reduceMotion,
          child: _posed(
            ownKey,
            own,
            reduceMotion,
            _posed(coveredKey, covered, reduceMotion, child!),
          ),
        );
      },
    );
  }
}
