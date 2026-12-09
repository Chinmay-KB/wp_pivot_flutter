import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'silverlight_easing.dart';

/// Timing and geometry of the Start page turnstile.
///
/// Every value is in logical pixels of a 480-wide page (the WP8.1 emulator
/// and a 480 dp Android phone) and is scaled by `width / 480` for other
/// widths. Sources, see `research/start-screen/turnstile-01/README.md`:
///
/// - **Fitted** from four emulator tile-launch recordings (about 15 fps):
///   the shared [hingeFraction], the perspective centre at the page centre,
///   [perspectiveDistance], and the per-position delays [rowDelay] and
///   [columnDelay] (lower rows and right columns leave first). The tapped
///   tile leaves last.
/// - **Windows Phone Toolkit** (Ms-PL, `TurnstileFeatherEffect`), consistent
///   with the fit but not measurable at 15 fps: the angles, durations and
///   the exponential easing with exponent 6.
/// - **Fitted** for the entry, from three emulator returns to Start (coverage
///   over time and frame-by-frame order): [enterDuration] and the entry
///   delays [enterRowDelay] and [enterColumnDelay], 0.7 of the exit's (lower
///   rows first, as on exit).
/// - **Provisional**: [tappedLag] and [enterAngle]. The recordings show the
///   page also settles from about 5–10 % depth on entry, which is not
///   modelled.
@immutable
class WpStartTurnstileSpec {
  const WpStartTurnstileSpec({
    this.hingeFraction = -0.2,
    this.perspectiveDistance = 2500,
    this.exitAngle = 50,
    this.exitDuration = const Duration(milliseconds: 250),
    this.exitCurve = const SilverlightEasing.exponential(
      exponent: 6,
      mode: SilverlightEasingMode.easeIn,
    ),
    this.enterAngle = -80,
    this.enterDuration = const Duration(milliseconds: 300),
    this.enterCurve = const SilverlightEasing.exponential(
      exponent: 6,
      mode: SilverlightEasingMode.easeOut,
    ),
    this.rowDelay = 0.32,
    this.columnDelay = 0.14,
    this.enterRowDelay = 0.224,
    this.enterColumnDelay = 0.098,
    this.tappedLag = const Duration(milliseconds: 80),
    this.referenceWidth = 480,
  });

  /// The shared vertical hinge, as a fraction of the page width from its
  /// left edge (fitted -96 px of 480; Toolkit `CenterOfRotationX` -0.2).
  final double hingeFraction;

  /// Camera distance in reference pixels (fitted; about 2,500).
  final double perspectiveDistance;

  /// Final Y rotation in degrees when leaving; the right side swings
  /// toward the viewer.
  final double exitAngle;
  final Duration exitDuration;
  final Curve exitCurve;

  /// Starting Y rotation in degrees when returning; the right side starts
  /// away from the viewer.
  final double enterAngle;
  final Duration enterDuration;
  final Curve enterCurve;

  /// Milliseconds of delay per reference pixel an item's centre sits above
  /// the lowest visible item's centre (fitted: about 36 ms per 111 px row).
  final double rowDelay;

  /// Milliseconds of delay per reference pixel an item's centre sits left
  /// of the rightmost visible item's centre (fitted: about 15 ms per column).
  final double columnDelay;

  /// [rowDelay] for the entry. Fitted with [enterDuration] against three
  /// returns to Start (calculator-home-confirmation-01 r01–r03): 0.7 of the
  /// exit's rate with a 300 ms turn cuts the coverage error to a third of
  /// the exit's rate with 350 ms.
  final double enterRowDelay;

  /// [columnDelay] for the entry; the same 0.7 of the exit's rate.
  final double enterColumnDelay;

  /// How long after the last other item the tapped item starts.
  final Duration tappedLag;

  /// The page width the pixel values refer to.
  final double referenceWidth;
}

enum _Phase { idle, exiting, exited, entering }

/// Drives a [WpStartTurnstile]: leaving the page before an app opens, and
/// returning to it.
class WpStartTurnstileController extends ChangeNotifier {
  _WpStartTurnstileState? _state;

  void _changed() => notifyListeners();

  /// Whether the page is mid-transition or has left.
  bool get isActive => _state?._phase != _Phase.idle;

  /// Turns every item out, the item registered as [tapped] last. Completes
  /// when the last item has gone. Items stay hidden until [enter] or [reset].
  Future<void> exit({Object? tapped}) =>
      _state?._run(_Phase.exiting, tapped) ?? Future<void>.value();

  /// Turns every item back in. Completes when the last item settles.
  Future<void> enter() =>
      _state?._run(_Phase.entering, null) ?? Future<void>.value();

  /// Shows the page at rest at once.
  void reset() => _state?._reset();
}

/// A page whose [WpStartTurnstileItem]s leave and return together, turning
/// about one shared vertical hinge left of the page, seen with one shared
/// perspective centred on the page, each item starting at its own time.
///
/// Positions are read in this widget's coordinates when a transition starts,
/// so place it around the visible page (the viewport), not around scrolled
/// content. Input to the page is blocked while a transition runs or the page
/// has left.
class WpStartTurnstile extends StatefulWidget {
  const WpStartTurnstile({
    super.key,
    required this.controller,
    required this.child,
    this.spec = const WpStartTurnstileSpec(),
  });

  final WpStartTurnstileController controller;
  final WpStartTurnstileSpec spec;
  final Widget child;

  @override
  State<WpStartTurnstile> createState() => _WpStartTurnstileState();
}

class _ItemTiming {
  _ItemTiming(this.delayMs);
  final double delayMs;
}

class _WpStartTurnstileState extends State<WpStartTurnstile>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final Set<_RenderTurnstileItem> _items = <_RenderTurnstileItem>{};
  final Map<_RenderTurnstileItem, _ItemTiming> _timing =
      <_RenderTurnstileItem, _ItemTiming>{};
  _Phase _phase = _Phase.idle;
  double _elapsedMs = 0;
  double _totalMs = 0;
  bool _reduced = false;
  Completer? _done;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void didUpdateWidget(WpStartTurnstile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller._state == this) oldWidget.controller._state = null;
      widget.controller._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _ticker.dispose();
    _complete();
    super.dispose();
  }

  RenderBox? get _box => context.findRenderObject() as RenderBox?;

  Future<void> _run(_Phase phase, Object? tapped) {
    final box = _box;
    if (!mounted || box == null || !box.hasSize) return Future<void>.value();
    _complete();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _layoutTimings(box, phase, tapped);
    _phase = phase;
    _elapsedMs = 0;
    _done = Completer();
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    _repaintItems();
    widget.controller._changed();
    return _done!.future;
  }

  void _layoutTimings(RenderBox box, _Phase phase, Object? tapped) {
    final spec = widget.spec;
    final k = box.size.width / spec.referenceWidth;
    final page = Offset.zero & box.size;
    _timing.clear();
    final centres = <_RenderTurnstileItem, Offset>{};
    final whole = <_RenderTurnstileItem>{};
    for (final item in _items) {
      if (!item.attached || !item.hasSize) continue;
      final rect = MatrixUtils.transformRect(
        item.getTransformTo(box),
        Offset.zero & item.size,
      );
      if (!rect.overlaps(page)) continue;
      centres[item] = rect.center;
      if (_contains(page, rect)) whole.add(item);
    }
    final others = centres.entries.where((e) => e.key.id != tapped || tapped == null);
    // The reference corner is the lowest and rightmost fully visible item:
    // natively a tile cut by the screen edge leaves with the lowest whole row,
    // not ahead of it (calendar-confirmation-01 r02 f12: Kid's Corner is
    // turning while the Photos strip below it is still flat).
    final reference = others.where((e) => whole.contains(e.key)).toList();
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final e in reference.isEmpty ? others : reference) {
      maxX = math.max(maxX, e.value.dx);
      maxY = math.max(maxY, e.value.dy);
    }
    final entering = phase == _Phase.entering;
    final rowDelay = entering ? spec.enterRowDelay : spec.rowDelay;
    final columnDelay = entering ? spec.enterColumnDelay : spec.columnDelay;
    var last = 0.0;
    for (final e in others) {
      final d = _reduced
          ? 0.0
          : rowDelay * math.max(0.0, maxY - e.value.dy) / k +
              columnDelay * math.max(0.0, maxX - e.value.dx) / k;
      _timing[e.key] = _ItemTiming(d);
      last = math.max(last, d);
    }
    for (final e in centres.entries) {
      if (tapped != null && e.key.id == tapped) {
        _timing[e.key] = _ItemTiming(_reduced ? 0 : last + spec.tappedLag.inMicroseconds / 1000);
        last = _timing[e.key]!.delayMs;
      }
    }
    final duration = _durationMs(phase);
    _totalMs = last + duration;
  }

  static bool _contains(Rect outer, Rect inner) =>
      inner.left >= outer.left - 0.5 &&
      inner.top >= outer.top - 0.5 &&
      inner.right <= outer.right + 0.5 &&
      inner.bottom <= outer.bottom + 0.5;

  double _durationMs(_Phase phase) {
    if (_reduced) return 150;
    final d = phase == _Phase.entering
        ? widget.spec.enterDuration
        : widget.spec.exitDuration;
    return d.inMicroseconds / 1000;
  }

  void _tick(Duration elapsed) {
    _elapsedMs = elapsed.inMicroseconds / 1000;
    if (_elapsedMs >= _totalMs) {
      _elapsedMs = _totalMs;
      _ticker.stop();
      _phase = _phase == _Phase.exiting ? _Phase.exited : _Phase.idle;
      _repaintItems();
      widget.controller._changed();
      if (mounted) setState(() {});
      _complete();
      return;
    }
    _repaintItems();
  }

  void _reset() {
    if (_ticker.isActive) _ticker.stop();
    _phase = _Phase.idle;
    _repaintItems();
    widget.controller._changed();
    if (mounted) setState(() {});
    _complete();
  }

  void _complete() {
    final done = _done;
    _done = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _repaintItems() {
    for (final item in _items) {
      item.markNeedsPaint();
    }
  }

  /// The pose of [item] now: visible, and its transform in page coordinates.
  ({bool visible, Matrix4? transform, double opacity}) _pose(
      _RenderTurnstileItem item) {
    switch (_phase) {
      case _Phase.idle:
        return (visible: true, transform: null, opacity: 1);
      case _Phase.exited:
        return (visible: false, transform: null, opacity: 0);
      case _Phase.exiting:
      case _Phase.entering:
        break;
    }
    final timing = _timing[item];
    final entering = _phase == _Phase.entering;
    if (timing == null) {
      // Off-page items: gone while leaving, at rest when returning.
      return entering
          ? (visible: true, transform: null, opacity: 1)
          : (visible: false, transform: null, opacity: 0);
    }
    final duration = _durationMs(_phase);
    final local = _elapsedMs - timing.delayMs;
    if (_reduced) {
      final p = (local / duration).clamp(0.0, 1.0);
      return (visible: true, transform: null, opacity: entering ? p : 1 - p);
    }
    final spec = widget.spec;
    if (entering) {
      if (local < 0) return (visible: false, transform: null, opacity: 0);
      final p = (local / duration).clamp(0.0, 1.0);
      final angle = spec.enterAngle * (1 - spec.enterCurve.transform(p));
      return (visible: true, transform: _matrix(item, angle), opacity: 1);
    }
    if (local <= 0) return (visible: true, transform: null, opacity: 1);
    if (local >= duration) return (visible: false, transform: null, opacity: 0);
    final angle = spec.exitAngle * spec.exitCurve.transform(local / duration);
    return (visible: true, transform: _matrix(item, angle), opacity: 1);
  }

  /// The page-space turnstile for [angleDegrees], expressed in [item]'s
  /// local coordinates.
  Matrix4? _matrix(_RenderTurnstileItem item, double angleDegrees) {
    final box = _box;
    if (box == null || !box.hasSize || !item.attached) return null;
    final toPage = item.getTransformTo(box);
    final fromPage = Matrix4.tryInvert(toPage);
    if (fromPage == null) return null;
    final spec = widget.spec;
    final size = box.size;
    final k = size.width / spec.referenceWidth;
    final hinge = spec.hingeFraction * size.width;
    final cx = size.width / 2, cy = size.height / 2;
    final d = spec.perspectiveDistance * k;
    final t = angleDegrees * math.pi / 180;
    // Rotation about the vertical axis: a point at x-offset a from the hinge
    // moves to a·cos(t) and to depth a·sin(t), toward the viewer for t > 0.
    final rotate = Matrix4.identity()
      ..setEntry(0, 0, math.cos(t))
      ..setEntry(2, 0, math.sin(t))
      ..setEntry(0, 2, -math.sin(t))
      ..setEntry(2, 2, math.cos(t));
    // w = 1 - z/d: points toward the viewer (z > 0) are drawn larger.
    final perspective = Matrix4.identity()..setEntry(3, 2, -1 / d);
    final page = Matrix4.translationValues(cx, cy, 0)
      ..multiply(perspective)
      ..multiply(Matrix4.translationValues(hinge - cx, -cy, 0))
      ..multiply(rotate)
      ..multiply(Matrix4.translationValues(-hinge, 0, 0));
    return fromPage..multiply(page)..multiply(toPage);
  }

  @override
  Widget build(BuildContext context) {
    final blocking = _phase != _Phase.idle;
    return _TurnstileScope(
      state: this,
      phase: _phase,
      child: IgnorePointer(ignoring: blocking, child: widget.child),
    );
  }
}

class _TurnstileScope extends InheritedWidget {
  const _TurnstileScope({
    required this.state,
    required this.phase,
    required super.child,
  });

  final _WpStartTurnstileState state;
  final _Phase phase;

  @override
  bool updateShouldNotify(_TurnstileScope oldWidget) =>
      state != oldWidget.state;
}

/// One item of a [WpStartTurnstile] page, such as a Start tile.
///
/// [id] identifies the item for `exit(tapped: id)`. Outside a
/// [WpStartTurnstile] the child is painted unchanged.
class WpStartTurnstileItem extends SingleChildRenderObjectWidget {
  const WpStartTurnstileItem({super.key, required this.id, super.child});

  final Object id;

  @override
  RenderObject createRenderObject(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_TurnstileScope>();
    return _RenderTurnstileItem(id: id, scope: scope?.state);
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    final scope = context.dependOnInheritedWidgetOfExactType<_TurnstileScope>();
    (renderObject as _RenderTurnstileItem)
      ..id = id
      ..scope = scope?.state;
  }
}

class _RenderTurnstileItem extends RenderProxyBox {
  _RenderTurnstileItem({required this.id, _WpStartTurnstileState? scope})
      : _scope = scope;

  Object id;
  _WpStartTurnstileState? _scope;

  set scope(_WpStartTurnstileState? value) {
    if (value == _scope) return;
    if (attached) _scope?._items.remove(this);
    _scope = value;
    if (attached) _scope?._items.add(this);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scope?._items.add(this);
  }

  @override
  void detach() {
    _scope?._items.remove(this);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final scope = _scope;
    if (scope == null || child == null) return super.paint(context, offset);
    final pose = scope._pose(this);
    if (!pose.visible || pose.opacity <= 0) {
      layer = null;
      return;
    }
    void paintChild(PaintingContext c, Offset o) {
      if (pose.opacity < 1) {
        c.pushOpacity(o, (pose.opacity * 255).round(), super.paint);
      } else {
        super.paint(c, o);
      }
    }

    final transform = pose.transform;
    if (transform == null) {
      layer = null;
      paintChild(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      transform,
      paintChild,
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final pose = _scope?._pose(this);
    final t = pose?.transform;
    if (t != null) transform.multiply(t);
  }
}
