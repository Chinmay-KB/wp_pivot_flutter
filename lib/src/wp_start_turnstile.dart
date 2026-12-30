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
///
/// A run is played by [exit] and [enter] with a ticker of its own. An app
/// that has its own clock (a route animation, two pages moving together)
/// calls [prepareExit] or [prepareEnter], then [seek] with the time it wants
/// shown, and ends the run with [reset].
class WpStartTurnstileController extends ChangeNotifier {
  _WpStartTurnstileState? _state;

  void _changed() => notifyListeners();

  /// Whether the page is mid-transition or has left.
  bool get isActive => _state?._phase != _Phase.idle;

  /// Turns every item out, the item registered as [tapped] last. Completes
  /// when the last item has gone. Items stay hidden until [enter] or [reset].
  ///
  /// The future also completes when the run is replaced, turned with
  /// [turnBack], stopped by [seek] or ended by [reset].
  Future<void> exit({Object? tapped}) =>
      _state?._run(false, tapped) ?? Future<void>.value();

  /// Turns every item back in. Completes when the last item settles.
  Future<void> enter() => _state?._run(true, null) ?? Future<void>.value();

  /// Lays out the start times of an exit now, as [exit] does, but starts no
  /// ticker: the items show their pose at time zero and [seek] moves them.
  /// Returns the whole length of the run, zero when the turnstile is not
  /// attached or has nothing on screen. In an entry, an item built later
  /// (a lazy list) gets its start time when first painted and may lengthen
  /// the run.
  ///
  /// While a run is prepared the items are painted once into a layer of
  /// their own; [reset] ends the run and removes the layers.
  Duration prepareExit({Object? tapped}) =>
      _state?._prepare(false, tapped, external: true) ?? Duration.zero;

  /// Lays out the start times of an entry, see [prepareExit].
  Duration prepareEnter() =>
      _state?._prepare(true, null, external: true) ?? Duration.zero;

  /// Shows the prepared run at [elapsed], clamped to its [length], forwards
  /// or backwards. At the end of an exit the items are gone, at the end of an
  /// entry they are at rest; seeking back from an end shows the run again.
  ///
  /// A negative [elapsed] is a run that has not begun: an entry shows
  /// nothing, an exit is the page at rest. So `prepareEnter()` followed by
  /// `seek(const Duration(milliseconds: -1))` in the same frame hides every
  /// item until the app starts the entry; from time zero on the poses are
  /// those of [enter]. Only the upper end is clamped.
  ///
  /// Does nothing when no run is prepared or playing. A run played by a
  /// ticker is stopped, and a future waiting for it completes.
  ///
  /// The run stays prepared at either end until [reset] (or [exit], [enter]
  /// or [prepareExit] start another one).
  void seek(Duration elapsed) => _state?._seek(elapsed);

  /// The whole length of the run in hand, zero when there is none. An item
  /// built after the run was prepared (a lazy list) can lengthen an entry
  /// when it is first painted, so read this again after the frame that built
  /// it; listeners are not told, as that happens while painting.
  Duration get length => _state?._length ?? Duration.zero;

  /// Turns the run that plays round: it goes back the way it came, from where
  /// it stands, to its beginning (after an exit the page at rest, after an
  /// entry the items gone), with no jump in any pose. Works from a prepared
  /// run and from the end of a finished exit too. Turning back again goes on
  /// forwards.
  ///
  /// A future waiting for the run that is turned completes at the turn. The
  /// returned future completes when the turned run ends, is turned again,
  /// replaced or [reset]. Does nothing when there is no run.
  Future<void> turnBack() => _state?._turnBack() ?? Future<void>.value();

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
/// has left, unless [blocksInput] is false.
class WpStartTurnstile extends StatefulWidget {
  const WpStartTurnstile({
    super.key,
    required this.controller,
    required this.child,
    this.spec = const WpStartTurnstileSpec(),
    this.blocksInput = true,
  });

  final WpStartTurnstileController controller;
  final WpStartTurnstileSpec spec;

  /// Whether the page ignores touches while a transition runs or the page
  /// has left. False leaves input to the app, for example to keep a back
  /// button working; the items themselves then still take touches at their
  /// resting place.
  final bool blocksInput;
  final Widget child;

  @override
  State<WpStartTurnstile> createState() => _WpStartTurnstileState();
}

class _ItemTiming {
  _ItemTiming(this.delayMs);
  final double delayMs;
}

/// Where an item sits on the page, worked out once per run.
class _Place {
  _Place(this.toPage) : fromPage = Matrix4.tryInvert(toPage);
  final Matrix4 toPage;
  final Matrix4? fromPage;
}

class _WpStartTurnstileState extends State<WpStartTurnstile>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final Set<_RenderTurnstileItem> _items = <_RenderTurnstileItem>{};
  final Map<_RenderTurnstileItem, _ItemTiming> _timing =
      <_RenderTurnstileItem, _ItemTiming>{};
  final Map<_RenderTurnstileItem, _Place> _places =
      <_RenderTurnstileItem, _Place>{};

  /// Items that were laid out when the run was prepared; any other item that
  /// shows up is a late one.
  final Set<_RenderTurnstileItem> _known = <_RenderTurnstileItem>{};
  _Phase _phase = _Phase.idle;

  /// Whether the run in hand (or the last one, while [_phase] is exited) is
  /// an entry.
  bool _entering = false;
  double _elapsedMs = 0;
  double _totalMs = 0;

  /// The ticker plays from [_baseMs] by [_dir] (1 forwards, -1 backwards).
  double _baseMs = 0;
  double _dir = 1;
  bool _reduced = false;
  Completer? _done;

  // What a late item needs to find its start time by the same rule.
  double _k = 1;
  double _refX = 0;
  double _refY = 0;
  Size _pageSize = Size.zero;

  /// Items paint into a layer of their own while a run is in hand, so a tick
  /// changes that layer and nothing is painted again.
  bool get _layered => _phase == _Phase.exiting || _phase == _Phase.entering;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void didUpdateWidget(WpStartTurnstile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller._state == this) {
        oldWidget.controller._state = null;
      }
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

  Future<void> _run(bool entering, Object? tapped) {
    if (_prepare(entering, tapped, external: false) == null) {
      return Future<void>.value();
    }
    return _play(1);
  }

  Duration get _length =>
      _phase == _Phase.idle ? Duration.zero : _lengthOf(_totalMs);

  static Duration _lengthOf(double ms) =>
      Duration(microseconds: (ms * 1000).round());

  /// Lays out the run and shows its time zero; null when it cannot.
  Duration? _prepare(bool entering, Object? tapped, {required bool external}) {
    final box = _box;
    if (!mounted || box == null || !box.hasSize) {
      return external ? Duration.zero : null;
    }
    _stop();
    final wasReduced = _reduced;
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _entering = entering;
    _layoutTimings(box, entering, tapped);
    if (external && _timing.isEmpty) _totalMs = 0;
    _elapsedMs = 0;
    _setPhase(entering ? _Phase.entering : _Phase.exiting);
    if (_layered && wasReduced != _reduced) {
      for (final item in _items) {
        item.markNeedsPaint();
      }
    }
    widget.controller._changed();
    // The page ignores touches from the first frame, not only once the app
    // happens to rebuild it.
    setState(() {});
    return _lengthOf(_totalMs);
  }

  /// Plays the run from where it stands, forwards ([dir] 1) or backwards.
  Future<void> _play(double dir) {
    _dir = dir;
    _baseMs = _elapsedMs;
    final done = _done = Completer();
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    return done.future;
  }

  void _stop() {
    if (_ticker.isActive) _ticker.stop();
    _complete();
  }

  void _seek(Duration elapsed) {
    if (_phase == _Phase.idle) return;
    _stop();
    final ms = elapsed.inMicroseconds / 1000;
    _elapsedMs = ms > _totalMs ? _totalMs : ms;
    if (_layered) {
      _poseItems();
    } else {
      // Back from an end: the run shows again.
      _setPhase(_entering ? _Phase.entering : _Phase.exiting);
    }
  }

  Future<void> _turnBack() {
    if (!mounted || _phase == _Phase.idle) return Future<void>.value();
    final playing = _ticker.isActive;
    final dir = playing
        ? -_dir
        : (_phase == _Phase.exited && _elapsedMs <= 0 ? 1.0 : -1.0);
    _stop();
    if (!_layered) _setPhase(_entering ? _Phase.entering : _Phase.exiting);
    return _play(dir);
  }

  void _layoutTimings(RenderBox box, bool entering, Object? tapped) {
    final spec = widget.spec;
    final k = box.size.width / spec.referenceWidth;
    final page = Offset.zero & box.size;
    _timing.clear();
    _places.clear();
    _known.clear();
    final centres = <_RenderTurnstileItem, Offset>{};
    final whole = <_RenderTurnstileItem>{};
    for (final item in _items) {
      if (!item.attached || !item.hasSize) continue;
      _known.add(item);
      final toPage = item.getTransformTo(box);
      final rect = MatrixUtils.transformRect(toPage, Offset.zero & item.size);
      if (!rect.overlaps(page)) continue;
      _places[item] = _Place(toPage);
      centres[item] = rect.center;
      if (_contains(page, rect)) whole.add(item);
    }
    final others =
        centres.entries.where((e) => e.key.id != tapped || tapped == null);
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
    // With nothing on the page yet, late items count from its lower right.
    _k = k;
    _pageSize = box.size;
    _refX = maxX.isFinite ? maxX : box.size.width;
    _refY = maxY.isFinite ? maxY : box.size.height;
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
        _timing[e.key] = _ItemTiming(
            _reduced ? 0 : last + spec.tappedLag.inMicroseconds / 1000);
        last = _timing[e.key]!.delayMs;
      }
    }
    final duration = _durationMs(entering);
    _totalMs = last + duration;
  }

  /// An item built after the run started (a lazy list): in an entry it gets a
  /// start time from its place, by the rule of [_layoutTimings], and the run
  /// grows to the end of its turn. In an exit it stays hidden.
  void _discover(_RenderTurnstileItem item) {
    _known.add(item);
    final box = _box;
    if (box == null || !box.hasSize) return;
    final toPage = item.getTransformTo(box);
    final rect = MatrixUtils.transformRect(toPage, Offset.zero & item.size);
    if (!rect.overlaps(Offset.zero & _pageSize)) return;
    _places[item] = _Place(toPage);
    final spec = widget.spec;
    final c = rect.center;
    final d = _reduced
        ? 0.0
        : spec.enterRowDelay * math.max(0.0, _refY - c.dy) / _k +
            spec.enterColumnDelay * math.max(0.0, _refX - c.dx) / _k;
    _timing[item] = _ItemTiming(d);
    // The run lasts until the late item has settled too.
    _totalMs = math.max(_totalMs, d + _durationMs(true));
  }

  void _forget(_RenderTurnstileItem item) {
    _timing.remove(item);
    _places.remove(item);
    _known.remove(item);
  }

  static bool _contains(Rect outer, Rect inner) =>
      inner.left >= outer.left - 0.5 &&
      inner.top >= outer.top - 0.5 &&
      inner.right <= outer.right + 0.5 &&
      inner.bottom <= outer.bottom + 0.5;

  double _durationMs(bool entering) {
    if (_reduced) return 150;
    final d = entering ? widget.spec.enterDuration : widget.spec.exitDuration;
    return d.inMicroseconds / 1000;
  }

  void _tick(Duration elapsed) {
    final ms = _baseMs + _dir * elapsed.inMicroseconds / 1000;
    final atEnd = _dir > 0 ? ms >= _totalMs : ms <= 0;
    if (!atEnd) {
      _elapsedMs = ms;
      _poseItems();
      return;
    }
    _elapsedMs = _dir > 0 ? _totalMs : 0;
    _ticker.stop();
    // An exit ends gone at its end, an entry at its beginning; the other two
    // ends are the page at rest.
    final gone = _entering ? _elapsedMs <= 0 : _elapsedMs >= _totalMs;
    _setPhase(gone ? _Phase.exited : _Phase.idle);
    widget.controller._changed();
    if (mounted) setState(() {});
    _complete();
  }

  void _reset() {
    if (_ticker.isActive) _ticker.stop();
    _setPhase(_Phase.idle);
    widget.controller._changed();
    if (mounted) setState(() {});
    _complete();
  }

  void _complete() {
    final done = _done;
    _done = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _setPhase(_Phase next) {
    final wasLayered = _layered;
    _phase = next;
    if (wasLayered == _layered) {
      _poseItems();
      return;
    }
    for (final item in _items) {
      item.layeringChanged();
    }
  }

  /// A tick: only the layer of each item changes, nothing is painted again.
  void _poseItems() {
    for (final item in _items) {
      item.markNeedsCompositedLayerUpdate();
    }
  }

  /// The pose of [item] now: visible, and its transform in page coordinates.
  /// [discover] lets an item built after the start of an entry find its time.
  ({bool visible, Matrix4? transform, double opacity}) _pose(
      _RenderTurnstileItem item,
      {bool discover = false}) {
    switch (_phase) {
      case _Phase.idle:
        return (visible: true, transform: null, opacity: 1);
      case _Phase.exited:
        return (visible: false, transform: null, opacity: 0);
      case _Phase.exiting:
      case _Phase.entering:
        break;
    }
    final entering = _phase == _Phase.entering;
    if (entering &&
        discover &&
        !_known.contains(item) &&
        item.attached &&
        item.hasSize) {
      _discover(item);
    }
    // Before its start an entry shows nothing and an exit is the page at rest.
    if (_elapsedMs < 0) {
      return entering
          ? (visible: false, transform: null, opacity: 0)
          : (visible: true, transform: null, opacity: 1);
    }
    if (entering && _elapsedMs >= _totalMs) {
      return (visible: true, transform: null, opacity: 1);
    }
    final timing = _timing[item];
    if (timing == null) {
      // Off-page items: gone while leaving, at rest when returning.
      return entering
          ? (visible: true, transform: null, opacity: 1)
          : (visible: false, transform: null, opacity: 0);
    }
    final duration = _durationMs(entering);
    final local = _elapsedMs - timing.delayMs;
    if (_reduced) {
      final p = (local / duration).clamp(0.0, 1.0);
      return (visible: true, transform: null, opacity: entering ? p : 1 - p);
    }
    final spec = widget.spec;
    if (entering) {
      if (local < 0) return (visible: false, transform: null, opacity: 0);
      if (local >= duration) {
        return (visible: true, transform: null, opacity: 1);
      }
      final p = local / duration;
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
    final place = _places[item];
    final fromPage = place?.fromPage;
    if (place == null || fromPage == null) return null;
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
    return fromPage.clone()
      ..multiply(page)
      ..multiply(place.toPage);
  }

  @override
  Widget build(BuildContext context) {
    final blocking = _phase != _Phase.idle && widget.blocksInput;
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
///
/// At rest an item adds no layer. While a run is in hand it is a repaint
/// boundary with a transform layer of its own: the child is painted once when
/// the run starts and once when it ends, not on each tick.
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

  static final Matrix4 _hidden = Matrix4.diagonal3Values(0, 0, 0);

  Object id;
  _WpStartTurnstileState? _scope;

  /// Reduced motion fades with an opacity layer inside the item's own layer.
  final LayerHandle<OpacityLayer> _opacity = LayerHandle<OpacityLayer>();

  set scope(_WpStartTurnstileState? value) {
    if (value == _scope) return;
    if (attached) _scope?._items.remove(this);
    _scope = value;
    if (attached) _scope?._items.add(this);
    layeringChanged();
  }

  /// The run began or ended: the item turns into a repaint boundary or back.
  void layeringChanged() {
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scope?._items.add(this);
    // An item built mid-run joins it as a repaint boundary.
    if (isRepaintBoundary) markNeedsCompositingBitsUpdate();
  }

  @override
  void detach() {
    _scope?._items.remove(this);
    _scope?._forget(this);
    super.detach();
  }

  @override
  void dispose() {
    _opacity.layer = null;
    super.dispose();
  }

  @override
  bool get isRepaintBoundary => _scope?._layered ?? false;

  @override
  bool get alwaysNeedsCompositing => isRepaintBoundary;

  @override
  OffsetLayer updateCompositedLayer(
      {required covariant TransformLayer? oldLayer}) {
    final layer = oldLayer ?? TransformLayer();
    final pose = _scope?._pose(this, discover: true);
    layer.transform = pose == null || !pose.visible
        ? _hidden
        : pose.transform ?? Matrix4.identity();
    _opacity.layer?.alpha = _alpha(pose?.opacity ?? 1);
    return layer;
  }

  static int _alpha(double opacity) => (opacity * 255).round().clamp(0, 255);

  @override
  void paint(PaintingContext context, Offset offset) {
    final scope = _scope;
    if (scope == null || child == null) return super.paint(context, offset);
    switch (scope._phase) {
      case _Phase.idle:
        _opacity.layer = null;
        super.paint(context, offset);
      case _Phase.exited:
        _opacity.layer = null;
      case _Phase.exiting:
      case _Phase.entering:
        if (!scope._reduced) {
          _opacity.layer = null;
          super.paint(context, offset);
          return;
        }
        final pose = scope._pose(this, discover: true);
        _opacity.layer = context.pushOpacity(
          offset,
          _alpha(pose.opacity),
          super.paint,
          oldLayer: _opacity.layer,
        );
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final pose = _scope?._pose(this);
    final t = pose?.transform;
    if (t != null) transform.multiply(t);
  }
}
