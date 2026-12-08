import 'package:flutter/widgets.dart';

import '../wp_phone_theme.dart';
import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'tile_size.dart';

/// Renders [WpNotificationQueueContent]: face `i` is notification `i`, or
/// the base face when the queue is empty or the tile is small.
///
/// Evidence (spike S4, #126, medium tile, WNS build):
/// - notifications change with the same rotation as a flip;
/// - the badge is a white number in a black circle at the top right, and
///   stays on every notification.
///
/// Assumptions: the badge's size and inset, its font, and that it turns
/// with the face rather than staying still (unknown). Wide queue and badge
/// were not tested.
class NotificationQueueTileTemplate extends LiveTileTemplate {
  const NotificationQueueTileTemplate(this.content);

  final WpNotificationQueueContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.flip;

  @override
  Duration get duration => WpLiveTileMotion.flipDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) {
    final notifications = content.notifications;
    final face = size == WpTileSize.small || notifications.isEmpty
        ? content.base(context, size)
        : notifications[index].builder(context, size);
    final badge = content.badgeCount;
    if (badge == 0) return face;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        face,
        Positioned(
          top: badgeInset,
          right: badgeInset,
          child: WpTileBadge(
              count: badge.clamp(0, WpIconicTileContent.maxDisplayedCount)),
        ),
      ],
    );
  }

  /// Assumption: distance from the tile's top and right edges.
  static const badgeInset = 8.0;
}

/// A circled badge number. Its size and font size are assumptions.
class WpTileBadge extends StatelessWidget {
  const WpTileBadge({required this.count}) : super(key: badgeKey);

  final int count;

  static const badgeKey = ValueKey<String>('wp-live-tile-badge');

  /// Assumption: circle diameter in logical pixels.
  static const extent = 30.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: extent,
      height: extent,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xff000000),
        shape: BoxShape.circle,
      ),
      child: Text(
        '$count',
        style: TextStyle(
          color: const Color(0xffffffff),
          fontFamily: WpPhoneTheme.of(context).fontFamily,
          fontSize: 17,
          height: 1,
        ),
      ),
    );
  }
}
