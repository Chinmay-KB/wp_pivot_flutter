import 'package:flutter/widgets.dart';

import 'tile_size.dart';

/// Builds one face of a live tile at a given size.
///
/// The builder receives the size the tile is shown at, so one content object
/// can lay itself out for small, medium and wide. Callers supply all content:
/// the package never fetches data (plan section *Package design*, #134).
typedef WpTileFaceBuilder = Widget Function(BuildContext context, WpTileSize size);

/// What a live tile shows and how it changes.
///
/// The templates mirror the Windows Phone 8 app tile templates
/// (`FlipTileData`, `CycleTileData`, `IconicTileData`) and the notification
/// queue. The *motion* of each template is measured from the shell (#134);
/// the descriptions here state data, not motion.
///
/// Small tiles never animate their content (catalogue row LT-SMALL, to be
/// confirmed by capture): each template states what its small tile shows.
@immutable
sealed class WpLiveTileContent {
  const WpLiveTileContent();
}

/// The flip template: a front face and an optional back face.
///
/// Medium and wide tiles alternate between [front] and [back]. A small tile
/// shows [front] only. Without a [back], the tile never flips.
final class WpFlipTileContent extends WpLiveTileContent {
  const WpFlipTileContent({required this.front, this.back});

  final WpTileFaceBuilder front;
  final WpTileFaceBuilder? back;
}

/// The cycle template: up to nine images shown in turn.
///
/// A small tile shows [smallImage], or the first image when that is null,
/// without cycling. How the shell moves between images (a slide, a slow pan,
/// or both) is classified from capture.
final class WpCycleTileContent extends WpLiveTileContent {
  const WpCycleTileContent({
    required this.images,
    this.smallImage,
    this.overlay,
  }) : assert(images.length >= 1 && images.length <= 9,
            'A cycle tile shows 1 to 9 images.');

  /// Images in display order. One to nine.
  final List<ImageProvider> images;

  /// What the small tile shows. Defaults to the first of [images].
  final ImageProvider? smallImage;

  /// Optional content drawn over the images, such as a title or count.
  final WpTileFaceBuilder? overlay;
}

/// The iconic template: an icon with a count; a wide tile adds message lines.
final class WpIconicTileContent extends WpLiveTileContent {
  const WpIconicTileContent({
    required this.icon,
    this.count = 0,
    this.wideLines = const <String>[],
  })  : assert(count >= 0 && count <= 99,
            'Iconic tiles show counts from 0 to 99; 0 hides the count.'),
        assert(wideLines.length <= 3, 'A wide iconic tile shows up to 3 lines.');

  final WpTileFaceBuilder icon;

  /// The count beside the icon. Zero hides it. Changing it is a motion to
  /// measure (catalogue row LT-ICON).
  final int count;

  /// Message lines shown by the wide tile. Up to three.
  final List<String> wideLines;
}

/// The notification queue: up to five notification faces shown in turn,
/// with an optional badge count.
///
/// The small tile shows [base] (with the badge) and doesn't rotate.
final class WpNotificationQueueContent extends WpLiveTileContent {
  const WpNotificationQueueContent({
    required this.base,
    this.notifications = const <WpTileFaceBuilder>[],
    this.badgeCount = 0,
  })  : assert(notifications.length <= 5,
            'The notification queue holds up to 5 notifications.'),
        assert(badgeCount >= 0 && badgeCount <= 99);

  /// The tile's own face, shown when the queue is empty and on small tiles.
  final WpTileFaceBuilder base;

  /// Newest first. Up to five.
  final List<WpTileFaceBuilder> notifications;

  /// Zero hides the badge.
  final int badgeCount;
}
