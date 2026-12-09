import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'tile_size.dart';

/// Renders [WpCycleTileContent]: face `i` is frame `i`.
///
/// What spike S0 (#126) saw on a medium tile, and what this does:
/// - the next image slides up from the bottom, pushing the old one out,
///   edge to edge with no gap (the tile builds the next face hidden while it
///   rests, so its images are decoded when the slide starts);
/// - frames are drawn about 20 % darker
///   (`WpLiveTileMotion.cycleFrameBrightness`, on every frame);
/// - each image pans: it is drawn taller than the tile and moves up inside
///   it (the view travels down the image), then holds until the next slide.
///   See [CyclePanFrame]. Only with [WpCycleTileContent.frameAspectRatio];
///   without it a frame fills the tile and doesn't pan.
///
/// Unknown:
/// - whether the small face ([WpCycleTileContent.small]) is dimmed. S0
///   didn't measure it, so it is drawn as built and doesn't pan;
/// - the dimming and the pan at small and wide: S0 measured medium only.
///   Frames are dimmed and pan the same way at every size.
class CycleTileTemplate extends LiveTileTemplate {
  const CycleTileTemplate(this.content);

  final WpCycleTileContent content;

  /// The key of the box a panning frame is laid out in: its rect is where
  /// the frame is drawn, before the tile's clip.
  static const frameKey = ValueKey<String>('wp-live-tile-cycle-frame');

  @override
  LiveTileTransition get transition => LiveTileTransition.slideUp;

  @override
  Duration get duration => WpLiveTileMotion.cycleSlideDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) {
    final small = content.small;
    if (size == WpTileSize.small && small != null) return small(context, size);
    final frame = content.frames[index](context, size);
    final ratio = content.frameAspectRatio;
    return dimmed(ratio == null ? frame : CyclePanFrame(aspectRatio: ratio, child: frame));
  }

  /// [child] with each colour channel scaled by the cycle brightness.
  static Widget dimmed(Widget child) {
    final k = WpLiveTileMotion.cycleFrameBrightness.value;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(<double>[
        k, 0, 0, 0, 0, //
        0, k, 0, 0, 0, //
        0, 0, k, 0, 0, //
        0, 0, 0, 1, 0, //
      ]),
      child: child,
    );
  }
}

/// One cycle frame, drawn larger than the tile and panned once.
///
/// Geometry, from one S0 sample (#126; a 691×336 image on a medium tile):
/// - the frame is `aspectRatio` wide for 1 tall, at least
///   `WpLiveTileMotion.cycleFrameOverscan` times the tile's height and at
///   least the tile's width, horizontally centred;
/// - its top moves from `inset × overflow` above the tile's top to
///   `(1 − inset) × overflow` above it, where overflow is the frame's height
///   minus the tile's and inset is `WpLiveTileMotion.cyclePanInset`;
/// - over `WpLiveTileMotion.cyclePanDuration` on
///   `WpLiveTileMotion.cyclePanCurve`, then it holds.
///
/// The pan starts when the frame is mounted: when the slide that brings it
/// in starts (S0's fit puts the pan's start within the slide's first frames),
/// or when the tile first shows it. The tile keeps a face's State across a
/// slide, so the frame being pushed out keeps its position. Under reduced
/// motion the frame holds where it is; one that mounts then holds at the
/// pan's start (an assumption: the native shell has no reduced motion).
///
/// The pan runs on a ticker, so it stops under `TickerMode(enabled: false)`;
/// time still counts, so it catches up when the ticker comes back. S5 saw
/// the cycle tile keep panning in edit mode.
class CyclePanFrame extends StatefulWidget {
  const CyclePanFrame({
    super.key,
    required this.aspectRatio,
    required this.child,
  }) : assert(aspectRatio > 0);

  /// Width over height of the frame.
  final double aspectRatio;
  final Widget child;

  /// The frame's rect in a [tile] of this size at pan progress [t] (0 to 1,
  /// before the curve), relative to the tile's top left.
  static Rect frameRect(Size tile, double aspectRatio, double t) {
    final height = math.max(
      tile.height * WpLiveTileMotion.cycleFrameOverscan.value,
      tile.width / aspectRatio,
    );
    final width = height * aspectRatio;
    final overflow = height - tile.height;
    final inset = WpLiveTileMotion.cyclePanInset.value;
    final eased = WpLiveTileMotion.cyclePanCurve.value.transform(t.clamp(0.0, 1.0));
    final top = -overflow * (inset + (1 - 2 * inset) * eased);
    return Rect.fromLTWH((tile.width - width) / 2, top, width, height);
  }

  @override
  State<CyclePanFrame> createState() => _CyclePanFrameState();
}

class _CyclePanFrameState extends State<CyclePanFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pan = AnimationController(
    vsync: this,
    duration: WpLiveTileMotion.cyclePanDuration.value,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (LiveTileMotionScope.reducedMotionOf(context)) {
      _pan.stop();
    } else if (!_pan.isAnimating && !_pan.isCompleted) {
      _pan.forward();
    }
  }

  @override
  void dispose() {
    _pan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tile = constraints.biggest;
          if (!tile.isFinite || tile.isEmpty) return widget.child;
          final start = CyclePanFrame.frameRect(tile, widget.aspectRatio, 0);
          final frame = Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: start.left,
                top: 0,
                width: start.width,
                height: start.height,
                child: SizedBox(key: CycleTileTemplate.frameKey, child: widget.child),
              ),
            ],
          );
          return AnimatedBuilder(
            animation: _pan,
            child: frame,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                  0, CyclePanFrame.frameRect(tile, widget.aspectRatio, _pan.value).top),
              child: child,
            ),
          );
        },
      ),
    );
  }
}
