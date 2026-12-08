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
///   queue is empty;
/// - People: the mosaic after that many steps (see [WpPeopleTileContent]).
///
/// Peek (WNS) is not a template here. Spike S3 (#126, medium only, medium-high
/// confidence) saw an edge-on rotation like a flip, though its settle looked
/// longer; a tracked fit decides. Until then use [WpFlipTileContent] with an
/// image face and a text face.
/// Photos and Me are recipes over cycle and flip until capture shows motion
/// of their own (plan, *Package design*).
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
/// Seen in spike S0 (#126, emulator): medium and wide tiles alternate front
/// and back by a rotation about the horizontal axis, and the back is not
/// mirrored; a small tile never flipped in 50 s and shows [front] only;
/// returning to Start from an app shows [front]. Without a [back], the tile
/// never flips.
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
/// Seen in spike S0 (#126, emulator, medium): the next frame slides up from
/// the bottom, pushing the old one out, then pans slowly downward for about
/// 4 s; frames are drawn about 20% darker
/// (`WpLiveTileMotion.cycleFrameBrightness`). Durations are unresolved.
/// Hypothesis: a small tile shows [small] (or the first frame) without
/// cycling.
final class WpCycleTileContent extends WpLiveTileContent {
  WpCycleTileContent({
    required List<WpTileFaceBuilder> frames,
    this.small,
    this.frameAspectRatio,
  })  : assert(frames.isNotEmpty && frames.length <= 9,
            'CycleTileData shows up to 9 images; at least 1 is required here.'),
        assert(frameAspectRatio == null || frameAspectRatio > 0),
        frames = List.unmodifiable(frames);

  /// The width-to-height ratio the frames are drawn at, so the tile can lay
  /// a frame out larger than itself and pan it; null fills the tile without
  /// panning. S0 saw a 691×336 image on a medium tile drawn at about 0.94
  /// scale, horizontally centred; the general scale and crop rule is
  /// unknown.
  final double? frameAspectRatio;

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
      other.small == small &&
      other.frameAspectRatio == frameAspectRatio;

  @override
  int get hashCode => Object.hash(Object.hashAll(frames), small, frameAspectRatio);
}

/// The iconic template (`IconicTileData`): an icon with a count; a wide
/// tile adds up to three message lines.
final class WpIconicTileContent extends WpLiveTileContent {
  WpIconicTileContent({
    required this.icon,
    this.count = 0,
    List<String> wideLines = const <String>[],
  })  : assert(count >= 0),
        assert(wideLines.length <= 3,
            'IconicTileData has WideContent1 to WideContent3.'),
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
/// Seen in spike S4 (#126), WNS build, medium only: all five notifications
/// rotate, each change is the same edge-on rotation with a settle as peek
/// (S3), and the badge is a circled number at the top right that stays on
/// every notification.
///
/// Order: five sent as Q1..Q5 were seen once as Q4, Q3, Q2, Q1, Q5, Q4. A
/// newest-to-oldest rule fits that one rotation but is a hypothesis; the
/// tile shows [notifications] in the order given, so a caller following
/// the hypothesis passes them newest first.
///
/// Also hypotheses: [base] shows only when the queue is empty, and a small
/// tile shows [base] with the badge and doesn't rotate. Wide is unseen.
final class WpNotificationQueueContent extends WpLiveTileContent {
  WpNotificationQueueContent({
    required this.base,
    List<WpTileNotification> notifications = const <WpTileNotification>[],
    this.badgeCount = 0,
  })  : assert(notifications.length <= 5,
            'EnableNotificationQueue holds up to 5 notifications.'),
        assert(badgeCount >= 0),
        notifications = List.unmodifiable(notifications);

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

/// The People tile: contact photos in a mosaic whose cells turn one at a
/// time.
///
/// Seen in spike S1 (#126), emulator. S1 doesn't state the tile size; the
/// 70 and 140 px cells imply medium:
/// - the mosaic mixes 1×1 cells (70 px, a third of the tile) and 2×2 cells
///   (140 px);
/// - one cell changes at a time, by a rotation about the horizontal axis
///   with a black gap mid-turn, like a small flip;
/// - the layout and which photo sits where change between turns;
/// - cells without a photo show an accent-tinted placeholder, and those
///   turn too.
///
/// Still unknown: the layout rule, the wide mosaic, the small tile (assumed
/// still here), and the timing. The tile picks layouts and photos from
/// [seed], so a given content always plays the same sequence.
///
/// Faces: each step turns one cell. Face *i* is the mosaic after *i* steps
/// from the initial mosaic, a pure function of ([photos], [seed], size,
/// *i*). The sequence is cyclic with period [faceCount] (the number of
/// photos, and at least 2 so that a tile of placeholders still moves):
/// step [faceCount] gives the initial mosaic again. So `jumpTo`, `reset`
/// and goldens are well defined.
final class WpPeopleTileContent extends WpLiveTileContent {
  WpPeopleTileContent({
    List<WidgetBuilder> photos = const <WidgetBuilder>[],
    this.seed = 0,
  }) : photos = List.unmodifiable(photos);

  /// Square photos, each filling the cell it is given. The caller chooses
  /// which contacts and in what priority; the package never reads contacts.
  final List<WidgetBuilder> photos;

  /// Picks the mosaic layouts and photo placement.
  final int seed;

  @override
  int faceCount(WpTileSize size) =>
      size == WpTileSize.small ? 1 : math.max(2, photos.length);

  @override
  bool operator ==(Object other) =>
      other is WpPeopleTileContent &&
      listEquals(other.photos, photos) &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(Object.hashAll(photos), seed);
}
