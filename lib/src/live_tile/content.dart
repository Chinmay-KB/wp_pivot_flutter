import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'tile_size.dart';

/// Builds one whole face of a live tile at a given size.
///
/// A face paints everything on its plane, including its background and any
/// title or count. Windows Phone flip tiles carry a separate back title and
/// back background, so these very likely move with the face; confirm in
/// LT-FLIP. Use the tile inside a `WpTile` with no `label` and a transparent
/// `color`.
///
/// The builder receives the size the tile is shown at, so one content object
/// can lay out small, medium and wide. Callers supply all content: the
/// package never fetches data (plan section *Package design*, #134).
typedef WpTileFaceBuilder = Widget Function(BuildContext context, WpTileSize size);

/// What a live tile shows.
///
/// Data only: the motion between faces is measured from the shell and
/// implemented by the tile (#130). Every content class is immutable. To
/// change what a tile shows, pass a new content object; the tile compares
/// contents with `==`.
///
/// Face numbering, used by `WpLiveTileController`:
/// - flip: 0 front, 1 back;
/// - cycle: the frame index;
/// - iconic: always 0 (a count change is a content update, not a face);
/// - notification queue: the notification index, or 0 for [base] when the
///   queue is empty.
///
/// Hypotheses to confirm by capture (catalogue rows LT-SMALL and others):
/// small tiles don't change faces, and each template's small presentation
/// is the one stated on its class.
///
/// The data classes stay together in this file because the type is sealed.
/// "One file per template" in the plan means the render widgets.
@immutable
sealed class WpLiveTileContent {
  const WpLiveTileContent();

  /// How many faces the tile can show at [size].
  int faceCount(WpTileSize size);
}

/// The flip template (`FlipTileData`): a front face and an optional back.
///
/// Hypothesis: medium and wide tiles alternate front and back, and a small
/// tile shows [front] only. Without a [back], the tile never flips.
final class WpFlipTileContent extends WpLiveTileContent {
  const WpFlipTileContent({required this.front, this.back});

  final WpTileFaceBuilder front;
  final WpTileFaceBuilder? back;

  @override
  int faceCount(WpTileSize size) =>
      back == null || size == WpTileSize.small ? 1 : 2;

  @override
  bool operator ==(Object other) =>
      other is WpFlipTileContent && other.front == front && other.back == back;

  @override
  int get hashCode => Object.hash(front, back);
}

/// The cycle template (`CycleTileData`): up to nine frames shown in turn.
///
/// Frames are builders rather than image providers, so a caller can decode
/// images ahead of time and the wpfidelity scenes stay deterministic.
/// Hypothesis: a small tile shows [small] (or the first frame) without
/// cycling. How the shell moves between frames (a slide, a slow pan, or
/// both) is classified from capture.
final class WpCycleTileContent extends WpLiveTileContent {
  WpCycleTileContent({required List<WpTileFaceBuilder> frames, this.small})
      : assert(frames.isNotEmpty && frames.length <= 9,
            'CycleTileData shows up to 9 images; at least 1 is required here.'),
        frames = List.unmodifiable(frames);

  /// Frames in display order. One to nine.
  final List<WpTileFaceBuilder> frames;

  /// The small tile's face. Defaults to the first frame.
  final WpTileFaceBuilder? small;

  @override
  int faceCount(WpTileSize size) =>
      size == WpTileSize.small ? 1 : frames.length;

  @override
  bool operator ==(Object other) =>
      other is WpCycleTileContent &&
      listEquals(other.frames, frames) &&
      other.small == small;

  @override
  int get hashCode => Object.hash(Object.hashAll(frames), small);
}

/// The iconic template (`IconicTileData`): an icon with a count; a wide
/// tile adds up to three message lines.
final class WpIconicTileContent extends WpLiveTileContent {
  WpIconicTileContent({
    required this.icon,
    int count = 0,
    List<String> wideLines = const <String>[],
  })  : assert(count >= 0),
        assert(wideLines.length <= 3,
            'IconicTileData has WideContent1 to WideContent3.'),
        count = count,
        wideLines = List.unmodifiable(wideLines);

  final WpTileFaceBuilder icon;

  /// Any count from 0. Zero hides it. The tile shows at most
  /// [maxDisplayedCount]; whether the phone shows "99" or "99+" beyond that
  /// is unknown. A change is a content update the tile animates (LT-ICON),
  /// not a face change.
  final int count;

  /// What the tile displays for [count].
  int get displayedCount => math.min(count, maxDisplayedCount);

  static const maxDisplayedCount = 99;

  /// Message lines for the wide tile. Up to three.
  final List<String> wideLines;

  @override
  int faceCount(WpTileSize size) => 1;

  @override
  bool operator ==(Object other) =>
      other is WpIconicTileContent &&
      other.icon == icon &&
      other.count == count &&
      listEquals(other.wideLines, wideLines);

  @override
  int get hashCode => Object.hash(icon, count, Object.hashAll(wideLines));
}

/// One notification in a [WpNotificationQueueContent].
@immutable
class WpTileNotification {
  const WpTileNotification({required this.id, required this.builder});

  /// Stable identity, so the tile can tell a new notification from a
  /// rebuild. Equal ids mean the same notification.
  final Object id;
  final WpTileFaceBuilder builder;

  @override
  bool operator ==(Object other) =>
      other is WpTileNotification && other.id == id && other.builder == builder;

  @override
  int get hashCode => Object.hash(id, builder);
}

/// The notification queue (WinRT `TileUpdater.EnableNotificationQueue`,
/// Windows Phone 8.1): up to five notifications shown in turn, with an
/// optional badge count.
///
/// Hypotheses pending spike S4: [base] shows only when the queue is empty,
/// the display order is the order given, and a small tile shows [base] with
/// the badge and doesn't rotate.
final class WpNotificationQueueContent extends WpLiveTileContent {
  WpNotificationQueueContent({
    required this.base,
    List<WpTileNotification> notifications = const <WpTileNotification>[],
    int badgeCount = 0,
  })  : assert(notifications.length <= 5,
            'EnableNotificationQueue holds up to 5 notifications.'),
        assert(badgeCount >= 0),
        notifications = List.unmodifiable(notifications),
        badgeCount = badgeCount;

  final WpTileFaceBuilder base;

  /// In display order. Up to five.
  final List<WpTileNotification> notifications;

  /// Any count from 0. Zero hides the badge. Displayed up to
  /// [WpIconicTileContent.maxDisplayedCount].
  final int badgeCount;

  @override
  int faceCount(WpTileSize size) =>
      size == WpTileSize.small || notifications.isEmpty ? 1 : notifications.length;

  @override
  bool operator ==(Object other) =>
      other is WpNotificationQueueContent &&
      other.base == base &&
      listEquals(other.notifications, notifications) &&
      other.badgeCount == badgeCount;

  @override
  int get hashCode =>
      Object.hash(base, Object.hashAll(notifications), badgeCount);
}
