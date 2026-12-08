import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'content.dart';
import 'cycle_tile.dart';
import 'flip_tile.dart';
import 'iconic_tile.dart';
import 'live_tile.dart';
import 'motion_constants.dart';
import 'notification_queue_tile.dart';
import 'tile_size.dart';

/// How a template moves from one face to the next.
enum LiveTileTransition {
  /// Rotation about the tile's horizontal axis: the old face turns edge-on,
  /// then the new face turns in, not mirrored (spikes S0, S3 and S4, #126).
  flip,

  /// The next face slides up from the bottom, pushing the old one out
  /// (spike S0, #126).
  slideUp,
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
      };

  LiveTileTransition get transition;

  /// Length of one full face change with motion.
  Duration get duration;

  /// Face [index] at [size], painting everything on its plane.
  Widget buildFace(BuildContext context, WpTileSize size, int index);
}

/// Lays out the plane of a live tile at rest or mid-change.
///
/// At rest the plane holds one face under an identity transform. During a
/// change, [progress] runs from 0 to 1 over the template's duration and the
/// plane shows [fromFace] and [face] as the transition dictates. With
/// [reducedMotion] every transition is a crossfade.
class LiveTilePlane extends StatelessWidget {
  const LiveTilePlane({
    super.key,
    required this.template,
    required this.size,
    required this.face,
    required this.fromFace,
    required this.progress,
    required this.reducedMotion,
  });

  final LiveTileTemplate template;
  final WpTileSize size;
  final int face;

  /// The face being left, or null at rest.
  final int? fromFace;
  final Animation<double> progress;
  final bool reducedMotion;

  Widget _face(BuildContext context, int index) => KeyedSubtree(
        key: WpLiveTile.faceKey(index),
        child: SizedBox.expand(child: template.buildFace(context, size, index)),
      );

  @override
  Widget build(BuildContext context) {
    final from = fromFace;
    if (from == null) {
      return Transform(
        key: WpLiveTile.planeKey,
        transform: Matrix4.identity(),
        child: _face(context, face),
      );
    }
    if (reducedMotion) {
      return Stack(
        key: WpLiveTile.planeKey,
        fit: StackFit.expand,
        children: <Widget>[
          FadeTransition(
            opacity: ReverseAnimation(progress),
            child: _face(context, from),
          ),
          FadeTransition(opacity: progress, child: _face(context, face)),
        ],
      );
    }
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) => switch (template.transition) {
        LiveTileTransition.flip => _flip(context, from, progress.value),
        LiveTileTransition.slideUp => _slide(context, from, progress.value),
      },
    );
  }

  Widget _flip(BuildContext context, int from, double t) {
    final firstHalf = t < 0.5;
    final angle = firstHalf
        ? WpLiveTileMotion.flipOutCurve.value.transform(t * 2) * math.pi / 2
        : -(1 - WpLiveTileMotion.flipInCurve.value.transform(t * 2 - 1)) *
            math.pi /
            2;
    return Transform(
      key: WpLiveTile.planeKey,
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, WpLiveTileMotion.flipPerspective.value)
        ..rotateX(angle),
      child: _face(context, firstHalf ? from : face),
    );
  }

  Widget _slide(BuildContext context, int from, double t) {
    final eased = WpLiveTileMotion.cycleSlideCurve.value.transform(t);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          return Transform(
            key: WpLiveTile.planeKey,
            transform: Matrix4.translationValues(0, -eased * height, 0),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: <Widget>[
                _face(context, from),
                Transform(
                  transform: Matrix4.translationValues(0, height, 0),
                  child: _face(context, face),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
