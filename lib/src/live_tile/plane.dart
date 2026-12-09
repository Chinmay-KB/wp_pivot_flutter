import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'content.dart';
import 'cycle_tile.dart';
import 'flip_tile.dart';
import 'iconic_tile.dart';
import 'live_tile.dart';
import 'motion_constants.dart';
import 'notification_queue_tile.dart';
import 'people_tile.dart';
import 'tile_size.dart';

/// How a template moves from one face to the next.
enum LiveTileTransition {
  /// Rotation about the tile's horizontal axis: the old face turns edge-on,
  /// then the new face turns in, not mirrored (spikes S0, S3 and S4, #126).
  flip,

  /// The next face slides up from the bottom, pushing the old one out
  /// (spike S0, #126).
  slideUp,

  /// One part of the face turns about its horizontal axis while the rest
  /// stays still (People, spike S1, #126). The template draws the turn
  /// ([LiveTileTemplate.buildTurn]); the plane doesn't move.
  cellTurn,
}

/// The render side of one live tile template: how each face looks and how
/// faces change. One implementation per template file. Internal to the
/// package.
abstract class LiveTileTemplate {
  const LiveTileTemplate();

  /// The template for [content].
  static LiveTileTemplate of(WpLiveTileContent content) => switch (content) {
        WpFlipTileContent() => FlipTileTemplate(content),
        WpCycleTileContent() => CycleTileTemplate(content),
        WpIconicTileContent() => IconicTileTemplate(content),
        WpNotificationQueueContent() => NotificationQueueTileTemplate(content),
        WpPeopleTileContent() => PeopleTileTemplate(content),
      };

  LiveTileTransition get transition;

  /// Length of one full face change with motion.
  Duration get duration;

  /// Face [index] at [size], painting everything on its plane.
  Widget buildFace(BuildContext context, WpTileSize size, int index);

  /// For [LiveTileTransition.cellTurn] only: the face mid-change from
  /// [from] to [to], at [t] from 0 to 1.
  Widget buildTurn(
          BuildContext context, WpTileSize size, int from, int to, double t) =>
      throw UnsupportedError('$runtimeType has no cell turn.');
}

/// Lays out the plane of a live tile at rest or mid-change.
///
/// At rest the plane holds one face under an identity transform. During a
/// change, [progress] runs from 0 to 1 over the template's duration and the
/// plane shows [fromFace] and [face] as the transition dictates. With
/// [reducedMotion] every transition is a crossfade.
///
/// The widget tree has the same shape at rest and in every transition, and
/// faces are keyed children of one `Stack`. So a face that stays on screen
/// keeps its State (a decoded image, its own animation) when a motion starts
/// and ends.
///
/// The [WpLiveTile.planeKey] widget is a `Transform`: a rotation during a
/// flip, a vertical translation during a slide, identity otherwise. A slide
/// is clipped to the tile. Whether the native flip paints past the tile's
/// bounds is unknown; here it isn't clipped.
class LiveTilePlane extends StatelessWidget {
  const LiveTilePlane({
    super.key,
    required this.template,
    required this.size,
    required this.face,
    required this.fromFace,
    required this.progress,
    required this.reducedMotion,
    this.warmFace,
  });

  final LiveTileTemplate template;
  final WpTileSize size;
  final int face;

  /// The face being left, or null at rest.
  final int? fromFace;
  final Animation<double> progress;
  final bool reducedMotion;

  /// The face the next change brings in, or null. A slide builds it, hidden,
  /// while the tile rests, so its images are decoded by the time it slides
  /// in: the native slide has the new image right behind the old one, with
  /// no gap. Ignored by the other transitions and under reduced motion.
  final int? warmFace;

  @override
  Widget build(BuildContext context) {
    return LiveTileMotionScope(
      reducedMotion: reducedMotion,
      child: LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: progress,
          builder: (context, _) => _plane(context, constraints.maxHeight),
        ),
      ),
    );
  }

  Widget _plane(BuildContext context, double height) {
    final from = fromFace;
    final t = progress.value;
    var plane = Matrix4.identity();
    var clip = false;
    final List<_Slot> slots;
    if (from == null) {
      slots = [_Slot(face)];
    } else if (reducedMotion) {
      slots = [_Slot(from, opacity: 1 - t), _Slot(face, opacity: t)];
    } else {
      switch (template.transition) {
        case LiveTileTransition.flip:
          final firstHalf = t < 0.5;
          final angle = firstHalf
              ? WpLiveTileMotion.flipOutCurve.value.transform(t * 2) *
                  math.pi /
                  2
              : -(1 - WpLiveTileMotion.flipInCurve.value.transform(t * 2 - 1)) *
                  math.pi /
                  2;
          plane = Matrix4.identity()
            ..setEntry(3, 2, WpLiveTileMotion.flipPerspective.value)
            ..rotateX(angle);
          slots = [_Slot(firstHalf ? from : face)];
        case LiveTileTransition.slideUp:
          final eased = WpLiveTileMotion.cycleSlideCurve.value.transform(t);
          plane = Matrix4.translationValues(0, -eased * height, 0);
          clip = true;
          slots = [_Slot(from), _Slot(face, dy: height)];
        case LiveTileTransition.cellTurn:
          // The face key follows the face mostly shown: [from] until the
          // turning part is edge-on, then [face].
          final edgeOn =
              WpLiveTileMotion.peopleTurnCurve.value.transform(t) >= 0.5;
          slots = [_Slot(edgeOn ? face : from, turn: (from, face, t))];
      }
    }
    final warm = warmFace;
    final warming = warm != null &&
        from == null &&
        !reducedMotion &&
        template.transition == LiveTileTransition.slideUp;
    return ClipRect(
      clipBehavior: clip ? Clip.hardEdge : Clip.none,
      child: Transform(
        key: WpLiveTile.planeKey,
        alignment: Alignment.center,
        transform: plane,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            for (final slot in slots)
              // The slot key keeps a face's element across rest and motion;
              // faceKey sits inside the slot's offset, so a face's measured
              // rect is where it is drawn.
              KeyedSubtree(
                key: ValueKey<int>(slot.index),
                child: Transform(
                  transform: Matrix4.translationValues(0, slot.dy, 0),
                  child: Opacity(
                    opacity: slot.opacity,
                    child: SizedBox.expand(
                      key: WpLiveTile.faceKey(slot.index),
                      child: _FaceContent(
                        template: template,
                        size: size,
                        index: slot.index,
                        turn: slot.turn,
                      ),
                    ),
                  ),
                ),
              ),
            // Not a face: no face key, nothing painted, no pointer. It is
            // built so the face's images load, and is gone when the slide
            // builds the face for real, which finds them in the image cache.
            // Its own motion holds still, as under reduced motion.
            if (warming)
              KeyedSubtree(
                key: const ValueKey<String>('wp-live-tile-warm'),
                child: Offstage(
                  child: LiveTileMotionScope(
                    reducedMotion: true,
                    child: KeyedSubtree(
                      key: ValueKey<int>(warm),
                      child: SizedBox.expand(
                        child: _FaceContent(template: template, size: size, index: warm),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Slot {
  const _Slot(this.index, {this.dy = 0, this.opacity = 1, this.turn});

  final int index;
  final double dy;
  final double opacity;

  /// For a cell turn: (from, to, t).
  final (int, int, double)? turn;
}

/// Tells faces whether the tile is in reduced motion, so a face's own
/// motion (the cycle pan) can hold still.
class LiveTileMotionScope extends InheritedWidget {
  const LiveTileMotionScope({
    super.key,
    required this.reducedMotion,
    required super.child,
  });

  final bool reducedMotion;

  /// False outside a live tile.
  static bool reducedMotionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<LiveTileMotionScope>()
          ?.reducedMotion ??
      false;

  @override
  bool updateShouldNotify(LiveTileMotionScope oldWidget) =>
      reducedMotion != oldWidget.reducedMotion;
}

/// One face's content. The face builder runs on every motion frame; the
/// face's State is kept (see [LiveTilePlane]).
class _FaceContent extends StatelessWidget {
  const _FaceContent({
    required this.template,
    required this.size,
    required this.index,
    this.turn,
  });

  final LiveTileTemplate template;
  final WpTileSize size;
  final int index;
  final (int, int, double)? turn;

  @override
  Widget build(BuildContext context) {
    final turn = this.turn;
    return turn == null
        ? template.buildFace(context, size, index)
        : template.buildTurn(context, size, turn.$1, turn.$2, turn.$3);
  }
}
