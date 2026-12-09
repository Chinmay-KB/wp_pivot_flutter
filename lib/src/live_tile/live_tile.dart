import 'dart:async';

import 'package:flutter/widgets.dart';

import 'content.dart';
import 'controller.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'scheduler.dart';
import 'tile_size.dart';

/// The animated content of a Windows Phone 8.1 live tile.
///
/// Place it as the `child` of a `WpTile` with no `label`, a transparent
/// `color`, and the same `size`. The tile keeps press feedback, semantics
/// and edit affordances; the faces paint everything else (see
/// `WpTileFaceBuilder`). The bounds come from the parent, normally a
/// `WpTileGrid` placement made with `WpTilePlacement.sized`.
///
/// Who moves it:
/// - when [scheduled] is true (the default without a [controller]), the
///   nearest `WpLiveTileScheduler`;
/// - a [controller] can step it too. A scheduled tile with a controller is
///   moved by both, which lets a launcher observe scheduled tiles.
///
/// Spike S0 (#126, emulator): content updated while the app was in front
/// was already showing when Start came back, with no extra flip. Whether an
/// update made while Start is visible triggers motion is unknown.
///
/// Updates (provisional until capture says otherwise):
/// - a new [content] during a motion: the motion finishes, and the new
///   content applies from the next face;
/// - an iconic count change: animated by the tile, not as a face change;
/// - a [size] change during a motion: snaps to rest, and a small tile goes to
///   face 0.
///
/// Reduced motion ([reducedMotion] or `MediaQuery.disableAnimationsOf`):
/// faces change with a crossfade (`WpLiveTileMotion.reducedMotionCrossfade`).
///
/// For the wpfidelity scenes, the tile puts [planeKey] on the moving plane
/// and [faceKey] on each face.
///
/// Contract (Freeze A, #123); implemented in #130.
class WpLiveTile extends StatefulWidget {
  const WpLiveTile({
    super.key,
    required this.size,
    required this.content,
    this.controller,
    bool? scheduled,
    this.reducedMotion = false,
  }) : scheduled = scheduled ?? controller == null;

  final WpTileSize size;
  final WpLiveTileContent content;
  final WpLiveTileController? controller;

  /// Whether the nearest `WpLiveTileScheduler` moves this tile.
  final bool scheduled;

  /// Forces reduced motion, ORed with `MediaQuery.disableAnimationsOf`.
  final bool reducedMotion;

  /// Key of the plane that moves during a face change.
  static const planeKey = ValueKey<String>('wp-live-tile-plane');

  /// Key of face [index].
  static ValueKey<String> faceKey(int index) =>
      ValueKey<String>('wp-live-tile-face-$index');

  @override
  State<WpLiveTile> createState() => _WpLiveTileState();
}

class _WpLiveTileState extends State<WpLiveTile>
    with SingleTickerProviderStateMixin
    implements WpLiveTileControllerBinding, WpLiveTileScheduleEntry {
  late final AnimationController _motion = AnimationController(vsync: this);

  /// The content being shown. During a motion it stays the content the
  /// motion started with; a newer [WpLiveTile.content] applies at the end.
  late WpLiveTileContent _content = widget.content;
  late LiveTileTemplate _template = LiveTileTemplate.of(_content);

  int _face = 0;
  int? _fromFace;
  Completer<void>? _done;
  bool _reducedMotion = false;
  bool _tickersEnabled = true;
  WpLiveTileSchedulerHandle? _scheduler;

  @override
  void initState() {
    super.initState();
    final controller = widget.controller;
    if (controller != null) {
      _face = _clamp(controller.initialFace);
      controller.attach(this);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = widget.reducedMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    // TickerMode.valuesOf, the replacement, is newer than the package's
    // minimum Flutter (3.22).
    // ignore: deprecated_member_use
    _tickersEnabled = TickerMode.of(context);
    if (!_tickersEnabled && _done != null) {
      _settle(duringBuild: true);
      _notifyLater();
    }
    _syncScheduler();
  }

  @override
  void didUpdateWidget(covariant WpLiveTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reducedMotion = widget.reducedMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.detach(this);
      widget.controller?.attach(this);
    }
    if (oldWidget.scheduled != widget.scheduled) _syncScheduler();
    // Listeners hear only about real changes: content that isn't == (an
    // inline closure) is rebuilt on every parent build, and a parent that
    // rebuilds on the controller would otherwise loop.
    final before = (_face, faceCount, _done != null);
    if (oldWidget.size != widget.size) {
      // A size change snaps to rest; a small tile goes to face 0.
      _settle(duringBuild: true);
      _content = widget.content;
      _template = LiveTileTemplate.of(_content);
      _face = widget.size == WpTileSize.small ? 0 : _clamp(_face);
    } else if (_done == null && widget.content != _content) {
      _applyContent(notify: false);
    }
    if ((_face, faceCount, _done != null) != before) _notifyLater();
  }

  @override
  void dispose() {
    _scheduler?.unregister(this);
    _scheduler = null;
    widget.controller?.detach(this);
    _complete();
    _motion.dispose();
    super.dispose();
  }

  void _syncScheduler() {
    final handle =
        widget.scheduled ? WpLiveTileScheduler.maybeOf(context) : null;
    if (identical(handle, _scheduler)) return;
    _scheduler?.unregister(this);
    _scheduler = handle;
    handle?.register(this);
  }

  int _clamp(int index) {
    final count = _content.faceCount(widget.size);
    return index < count ? index : 0;
  }

  void _applyContent({required bool notify}) {
    if (widget.content == _content) return;
    _content = widget.content;
    _template = LiveTileTemplate.of(_content);
    _face = _clamp(_face);
    if (notify) widget.controller?.notifyFromTile();
  }

  /// Tells the controller's listeners after the current build.
  void _notifyLater() {
    final controller = widget.controller;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(widget.controller, controller)) {
        controller.notifyFromTile();
      }
    });
  }

  void _complete() {
    final done = _done;
    _done = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  /// Ends any motion at once and shows the target face at rest. Called
  /// [duringBuild] from a lifecycle method, it neither marks the tile dirty
  /// nor notifies: the build that follows shows the result.
  void _settle({bool duringBuild = false}) {
    if (_done == null) return;
    _motion.stop();
    _complete();
    void rest() {
      _fromFace = null;
      _applyContent(notify: false);
    }

    duringBuild ? rest() : setState(rest);
  }

  void _onMotionEnd(Completer<void> motion) {
    // A stopped motion reports here later; ignore it if a newer one runs.
    if (!mounted || !identical(_done, motion)) return;
    setState(() {
      _fromFace = null;
      _applyContent(notify: false);
    });
    _complete();
    widget.controller?.notifyFromTile();
  }

  // --- WpLiveTileControllerBinding and WpLiveTileScheduleEntry ------------

  @override
  int get faceIndex => _face;

  @override
  int get faceCount => _content.faceCount(widget.size);

  @override
  bool get isAnimating => _done != null;

  @override
  Future<void> advance() {
    final running = _done;
    if (running != null) return running.future;
    final count = faceCount;
    if (count <= 1) return Future<void>.value();
    final next = (_face + 1) % count;
    if (!_tickersEnabled) {
      // Muted: no motion can run, so move without one.
      jumpTo(next);
      return Future<void>.value();
    }
    final done = _done = Completer<void>();
    setState(() {
      _fromFace = _face;
      _face = next;
    });
    _motion.duration = _reducedMotion
        ? WpLiveTileMotion.reducedMotionCrossfade.value
        : _template.duration;
    _motion.forward(from: 0).whenCompleteOrCancel(() => _onMotionEnd(done));
    widget.controller?.notifyFromTile();
    return done.future;
  }

  @override
  void jumpTo(int index) {
    assert(index >= 0 && index < faceCount, 'Face $index of $faceCount.');
    final wasAnimating = _done != null;
    _settle();
    // Settling can apply content deferred during the motion, with fewer
    // faces than [index] was checked against.
    final target = _clamp(index);
    if (target == _face && !wasAnimating) return;
    if (target != _face) setState(() => _face = target);
    widget.controller?.notifyFromTile();
  }

  @override
  Duration? get interval => wpLiveTileInterval(_content, widget.size);

  @override
  void reset() {
    final wasAnimating = _done != null;
    _settle();
    if (_face == 0 && !wasAnimating) return;
    if (_face != 0) setState(() => _face = 0);
    widget.controller?.notifyFromTile();
  }

  @override
  bool get canAdvance =>
      mounted &&
      _tickersEnabled &&
      _done == null &&
      faceCount > 1 &&
      _isOnScreen();

  /// Whether any part of the tile is inside its nearest scrollable's
  /// viewport (or the view, without one).
  bool _isOnScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final tile = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    Rect bounds;
    final scrollable = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (scrollable is RenderBox && scrollable.attached && scrollable.hasSize) {
      bounds = MatrixUtils.transformRect(
          scrollable.getTransformTo(null), Offset.zero & scrollable.size);
    } else {
      final view = View.of(context);
      bounds = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    }
    final overlap = tile.intersect(bounds);
    return overlap.width > 0 && overlap.height > 0;
  }

  @override
  Widget build(BuildContext context) {
    return LiveTilePlane(
      template: _template,
      size: widget.size,
      face: _face,
      fromFace: _fromFace,
      progress: _motion,
      reducedMotion: _reducedMotion,
      warmFace: faceCount > 1 ? (_face + 1) % faceCount : null,
    );
  }
}
